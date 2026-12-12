<?php
// POST /api/ai/notes-to-deck (multipart: images[] (JPG/PNG/WebP, ≤3 MB each), source=photo|pdf, quantity?, level?, title?, language?)
// Reads photos of notes (or PDF pages the app renders to images) with a vision model, then builds a flashcard deck.
// Free: 1 photo per deck, 1 deck/day. Pro: up to 8 photos/PDF pages per deck, 10 decks/day. PDFs are Pro only.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

const NOTES_MAX_BYTES  = 3 * 1024 * 1024;
const NOTES_FREE_PAGES = 1;
const NOTES_PRO_PAGES  = 8;

@set_time_limit(180);
$uid = authenticate();
$db  = getDB();

$source = ($_POST['source'] ?? 'photo') === 'pdf' ? 'pdf' : 'photo';
$isPro  = isUserPro($db, $uid);
if ($source === 'pdf' && !$isPro) {
    sendError('PDF notes to flashcards is part of RevisionDeck Pro (' . PRO_PRICE_LABEL . ').', 402);
}

// Normalise images[] / image uploads into a list.
$files = [];
$up = $_FILES['images'] ?? ($_FILES['image'] ?? null);
if (is_array($up)) {
    if (is_array($up['name'])) {
        foreach ($up['name'] as $i => $_) {
            $files[] = ['tmp_name' => $up['tmp_name'][$i], 'error' => $up['error'][$i], 'size' => $up['size'][$i]];
        }
    } else {
        $files[] = $up;
    }
}
$files = array_values(array_filter($files, fn($f) => ($f['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE));
if (!$files) sendError('Add at least one photo of your notes');

$maxPages = $isPro ? NOTES_PRO_PAGES : NOTES_FREE_PAGES;
if (count($files) > $maxPages) {
    if (!$isPro) sendError('Free plan reads 1 photo per deck. Pro reads up to ' . NOTES_PRO_PAGES . ' photos or PDF pages (' . PRO_PRICE_LABEL . ').', 402);
    $files = array_slice($files, 0, $maxPages);
}

$images = [];
foreach ($files as $f) {
    if ($f['error'] === UPLOAD_ERR_INI_SIZE || $f['error'] === UPLOAD_ERR_FORM_SIZE || $f['size'] > NOTES_MAX_BYTES) {
        sendError('Each photo must be under 3 MB.', 413);
    }
    if ($f['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($f['tmp_name'])) sendError('Upload failed. Please try again.');
    $mime = (@getimagesize($f['tmp_name']))['mime'] ?? '';
    if (!in_array($mime, ['image/jpeg', 'image/png', 'image/webp'], true)) sendError('Please send JPG, PNG or WebP images.');
    $images[] = [$mime, base64_encode(file_get_contents($f['tmp_name']))];
}

assertAiQuota($db, $uid, 'notes');
$profile  = loadAspirant($db, $uid);
$exam     = trim((string) ($_POST['exam'] ?? '')) ?: ($profile['exam'] ?? 'General');
$quantity = (int) ($_POST['quantity'] ?? 15);
$level    = in_array($_POST['level'] ?? '', DECK_LEVELS, true) ? $_POST['level'] : 'medium';

$prompt = "This is a page of a student's study notes or textbook for $exam (it may be handwritten, printed, or in Hindi). "
    . "Transcribe ALL the study content as plain text: headings, definitions, formulas (plain text such as x^2, sqrt(3)), "
    . "facts, lists and diagram labels. Keep the original language. Do not add commentary. "
    . "If the image has no readable study content, reply exactly: NO_CONTENT";

$texts  = [];
$errors = [];
foreach ($images as $i => [$mime, $b64]) {
    try {
        $t = trim(groqVision([], $prompt, $mime, $b64, 2500));
    } catch (RuntimeException $e) {
        try {
            $t = trim(geminiVision([], $prompt, $mime, $b64));
        } catch (RuntimeException $e2) {
            $errors[] = 'page ' . ($i + 1) . ': ' . $e->getMessage();
            continue;
        }
    }
    if ($t !== '' && stripos($t, 'NO_CONTENT') === false) $texts[] = $t;
}
$notes = trim(implode("\n\n", $texts));
if (mb_strlen($notes) < 40) {
    error_log('notes-to-deck: ' . implode(' | ', $errors));
    $detail = $uid === TEST_UID && $errors ? ' [' . implode(' | ', $errors) . ']' : '';
    sendError("Couldn't read study content from " . ($source === 'pdf' ? 'this PDF' : 'the photo')
        . '. Try a clearer, well-lit photo.' . $detail, 422);
}

try {
    $cards = generateCards($profile, $exam, '', mb_substr($notes, 0, 12000), $quantity, $level, $_POST['language'] ?? null);
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

$title = mb_substr(trim((string) ($_POST['title'] ?? '')), 0, 200);
if ($title === '') {
    $first = trim(strtok($notes, "\n"));
    $title = mb_substr($first !== '' && mb_strlen($first) <= 60 ? $first : 'Notes · ' . gmdate('j M'), 0, 80);
}
$subject = ($source === 'pdf' ? 'From PDF' : 'From photo') . ' · ' . deckSubtitle($level);
$deckId  = createDeckWithCards($db, $uid, $title, $exam, $subject, $cards, $level);
$quota   = recordAiUsage($db, $uid, 'notes');

sendSuccess([
    'deck_id'    => $deckId,
    'title'      => $title,
    'exam'       => $exam,
    'subject'    => $subject,
    'card_count' => count($cards),
    'pages_read' => count($texts),
    'ai_quota'   => $quota,
], 'Deck created from your notes');
