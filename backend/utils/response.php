<?php
function sendResponse(mixed $data, int $status = 200): never {
    http_response_code($status);
    header('Content-Type: application/json');
    echo json_encode($data);
    exit;
}

function sendError(string $message, int $status = 400): never {
    sendResponse(['success' => false, 'error' => $message], $status);
}

function sendSuccess(mixed $data, string $message = 'Success'): never {
    sendResponse(['success' => true, 'message' => $message, 'data' => $data]);
}
