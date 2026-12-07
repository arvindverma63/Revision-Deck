<?php
require_once __DIR__ . '/response.php';

/**
 * Resize and EXIF-orient limits by upload preset.
 * Keeps avatars/group icons compact (~15-35 KB) and chat/story media fast.
 */
function imageUploadSpec(string $preset): array {
    return match ($preset) {
        'avatar' => ['subdir' => 'avatars', 'maxW' => 400,  'maxH' => 400,  'quality' => 80, 'thumbW' => 160],
        'story'  => ['subdir' => 'stories', 'maxW' => 900,  'maxH' => 1600, 'quality' => 80, 'thumbW' => 320],
        default  => ['subdir' => 'chat',    'maxW' => 1080, 'maxH' => 1080, 'quality' => 78, 'thumbW' => 360],
    };
}

function resizeImageFile(string $srcPath, string $destPath, string $mime, int $maxW, int $maxH, int $quality): ?array {
    if (!function_exists('imagecreatefromstring') || !function_exists('imagecopyresampled')) {
        return null;
    }
    $bytes = @file_get_contents($srcPath);
    if ($bytes === false || $bytes === '') {
        return null;
    }
    $src = @imagecreatefromstring($bytes);
    if (!$src) {
        return null;
    }

    if ($mime === 'image/jpeg' && function_exists('exif_read_data')) {
        $exif = @exif_read_data($srcPath);
        $orientation = (int) ($exif['Orientation'] ?? 1);
        $angle = match ($orientation) {
            3 => 180,
            6 => -90,
            8 => 90,
            default => 0,
        };
        if ($angle !== 0 && function_exists('imagerotate')) {
            $rotated = @imagerotate($src, $angle, 0);
            if ($rotated) {
                imagedestroy($src);
                $src = $rotated;
            }
        }
    }

    $origW = imagesx($src);
    $origH = imagesy($src);
    if ($origW <= 0 || $origH <= 0) {
        imagedestroy($src);
        return null;
    }

    $scale = min($maxW / $origW, $maxH / $origH, 1.0);
    $dstW  = max(1, (int) round($origW * $scale));
    $dstH  = max(1, (int) round($origH * $scale));

    $dst = imagecreatetruecolor($dstW, $dstH);
    $isPng = ($mime === 'image/png');
    if ($isPng) {
        imagealphablending($dst, false);
        imagesavealpha($dst, true);
        $transparent = imagecolorallocatealpha($dst, 255, 255, 255, 127);
        imagefilledrectangle($dst, 0, 0, $dstW, $dstH, $transparent);
    } else {
        $white = imagecolorallocate($dst, 255, 255, 255);
        imagefilledrectangle($dst, 0, 0, $dstW, $dstH, $white);
    }

    imagecopyresampled($dst, $src, 0, 0, 0, 0, $dstW, $dstH, $origW, $origH);
    imagedestroy($src);

    $saved = false;
    $outExt = 'jpg';
    $outMime = 'image/jpeg';

    if ($isPng && @filesize($srcPath) < 350 * 1024) {
        $saved = @imagepng($dst, $destPath, 7);
        $outExt = 'png';
        $outMime = 'image/png';
    } else {
        imageinterlace($dst, true);
        $saved = @imagejpeg($dst, $destPath, $quality);
    }
    imagedestroy($dst);

    if (!$saved || !is_file($destPath)) {
        return null;
    }

    return ['path' => $destPath, 'ext' => $outExt, 'mime' => $outMime];
}

function saveUploadLocally(string $mainPath, ?string $thumbPath, string $ext, string $subdir): array {
    $uploadsRoot = realpath(__DIR__ . '/../uploads') ?: (__DIR__ . '/../uploads');
    $targetDir   = $uploadsRoot . DIRECTORY_SEPARATOR . $subdir;
    if (!is_dir($targetDir) && !@mkdir($targetDir, 0755, true)) {
        sendError('Could not prepare image storage directory', 500);
    }

    $htaccess = $uploadsRoot . DIRECTORY_SEPARATOR . '.htaccess';
    if (!is_file($htaccess)) {
        @file_put_contents($htaccess, "Options -Indexes\n<FilesMatch \"\\.(php|phtml|php3|php4|php5|phps|cgi|pl|sh)\$\">\n  Require all denied\n</FilesMatch>\n");
    }

    $token     = bin2hex(random_bytes(12));
    $mainName  = $token . '.' . $ext;
    $mainDest  = $targetDir . DIRECTORY_SEPARATOR . $mainName;
    $savedMain = @rename($mainPath, $mainDest) || (@copy($mainPath, $mainDest) && @unlink($mainPath));
    if (!$savedMain || !is_file($mainDest)) {
        sendError('Could not save uploaded image', 500);
    }
    @chmod($mainDest, 0644);

    $appUrl = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
    $url    = $appUrl . '/backend/uploads/' . $subdir . '/' . $mainName;

    $thumbUrl = $url;
    if ($thumbPath && is_file($thumbPath)) {
        $thumbName = $token . '_thumb.' . $ext;
        $thumbDest = $targetDir . DIRECTORY_SEPARATOR . $thumbName;
        if (@rename($thumbPath, $thumbDest) || (@copy($thumbPath, $thumbDest) && @unlink($thumbPath))) {
            @chmod($thumbDest, 0644);
            $thumbUrl = $appUrl . '/backend/uploads/' . $subdir . '/' . $thumbName;
        }
    }

    return ['url' => $url, 'thumb_url' => $thumbUrl];
}

/**
 * Validates and optimizes an image according to use-case preset, tries ImgBB when available,
 * and falls back to Hostinger local HTTPS storage if ImgBB is unavailable or rejects the key.
 */
function uploadFileToImgbb(array $file, string $preset = 'chat'): array {
    if (($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
        sendError('Image upload failed (code ' . (int) ($file['error'] ?? -1) . ')');
    }

    $tmp  = $file['tmp_name'] ?? '';
    $size = (int) ($file['size'] ?? 0);
    if ($tmp === '' || !is_uploaded_file($tmp) || $size <= 0) {
        sendError('Invalid uploaded file');
    }
    if ($size > 8 * 1024 * 1024) {
        sendError('Image must be 8 MB or smaller');
    }

    $info = @getimagesize($tmp);
    if (!$info || empty($info['mime'])) {
        sendError('File must be a valid image (JPEG, PNG, WebP or GIF)');
    }
    $allowedMimes = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
    if (!in_array($info['mime'], $allowedMimes, true)) {
        sendError('Unsupported image format');
    }

    $spec = imageUploadSpec($preset);
    $extMap = [
        'image/jpeg' => 'jpg',
        'image/png'  => 'png',
        'image/webp' => 'webp',
        'image/gif'  => 'gif',
    ];
    $ext        = $extMap[$info['mime']] ?? 'jpg';
    $mime       = $info['mime'];
    $workPath   = $tmp;
    $cleanupTmp = false;
    $thumbPath  = null;

    if ($mime !== 'image/gif') {
        $tempMain  = tempnam(sys_get_temp_dir(), 'rd_img_');
        $optimized = $tempMain ? resizeImageFile($tmp, $tempMain, $mime, $spec['maxW'], $spec['maxH'], $spec['quality']) : null;
        if ($optimized) {
            $workPath   = $optimized['path'];
            $ext        = $optimized['ext'];
            $mime       = $optimized['mime'];
            $cleanupTmp = true;

            $tempThumb = tempnam(sys_get_temp_dir(), 'rd_tmb_');
            $thumbRes  = $tempThumb ? resizeImageFile($workPath, $tempThumb, $mime, $spec['thumbW'], $spec['thumbW'], 72) : null;
            if ($thumbRes) {
                $thumbPath = $thumbRes['path'];
            } elseif ($tempThumb && is_file($tempThumb)) {
                @unlink($tempThumb);
            }
        } elseif ($tempMain && is_file($tempMain)) {
            @unlink($tempMain);
        }
    }

    $apiKey = trim($_ENV['IMGBB_API_KEY'] ?? '');
    if ($apiKey !== '') {
        $ch = curl_init('https://api.imgbb.com/1/upload');
        curl_setopt_array($ch, [
            CURLOPT_POST           => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CONNECTTIMEOUT => 5,
            CURLOPT_TIMEOUT        => 12,
            CURLOPT_POSTFIELDS     => [
                'key'   => $apiKey,
                'image' => new CURLFile($workPath, $mime, 'upload.' . $ext),
            ],
        ]);
        $resp = curl_exec($ch);
        $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($resp && $code >= 200 && $code < 300) {
            $json = json_decode($resp, true);
            $data = $json['data'] ?? null;
            $url  = $data['display_url'] ?? ($data['url'] ?? '');
            if (!empty($json['success']) && $url !== '') {
                $thumbUrl = $data['thumb']['url'] ?? $url;
                if ($cleanupTmp && is_file($workPath)) @unlink($workPath);
                if ($thumbPath && is_file($thumbPath)) @unlink($thumbPath);
                return ['url' => $url, 'thumb_url' => $thumbUrl];
            }
        }
    }

    if (!$cleanupTmp) {
        $copied = tempnam(sys_get_temp_dir(), 'rd_loc_');
        if (!$copied || !@copy($tmp, $copied)) {
            if ($thumbPath && is_file($thumbPath)) @unlink($thumbPath);
            sendError('Could not process uploaded image', 500);
        }
        $workPath = $copied;
    }

    return saveUploadLocally($workPath, $thumbPath, $ext, $spec['subdir']);
}
