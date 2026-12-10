<?php
require_once 'config/env.php';
require_once 'utils/response.php';

loadEnv(__DIR__ . '/.env');

header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit;
}

$uri    = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
// Strip deployment prefix:
//   /backend            → production (revision.fakepicker.com/backend/...)
//   /revisiondeck-backend → XAMPP local
$uri    = preg_replace('#^/(backend|revisiondeck-backend)#', '', $uri);
$method = $_SERVER['REQUEST_METHOD'];

match (true) {
    $uri === '/api/auth/verify'                && $method === 'POST' => require 'api/auth/verify.php',
    $uri === '/api/users/update'               && $method === 'POST' => require 'api/users/update.php',
    $uri === '/api/users/me'                   && $method === 'GET'  => require 'api/users/me.php',
    $uri === '/api/users/fcm-token'            && $method === 'POST' => require 'api/users/fcm_token.php',
    $uri === '/api/chat/updates'               && $method === 'GET'  => require 'api/chat/updates.php',
    $uri === '/api/users/avatar'               && $method === 'POST' => require 'api/users/avatar.php',
    $uri === '/api/users/profile'              && $method === 'GET'  => require 'api/users/profile.php',
    $uri === '/api/stories/list'               && $method === 'GET'  => require 'api/stories/list.php',
    $uri === '/api/stories/create'             && $method === 'POST' => require 'api/stories/create.php',
    $uri === '/api/stories/view'               && $method === 'POST' => require 'api/stories/view.php',
    $uri === '/api/stories/delete'             && $method === 'POST' => require 'api/stories/delete.php',
    $uri === '/api/posts/feed'                 && $method === 'GET'  => require 'api/posts/feed.php',
    $uri === '/api/posts/get'                  && $method === 'GET'  => require 'api/posts/get.php',
    $uri === '/api/posts/create'               && $method === 'POST' => require 'api/posts/create.php',
    $uri === '/api/posts/like'                 && $method === 'POST' => require 'api/posts/like.php',
    $uri === '/api/posts/comment'              && $method === 'POST' => require 'api/posts/comment.php',
    $uri === '/api/posts/comment-like'         && $method === 'POST' => require 'api/posts/comment_like.php',
    $uri === '/api/posts/tags'                 && $method === 'GET'  => require 'api/posts/tags.php',
    $uri === '/api/posts/delete'               && $method === 'POST' => require 'api/posts/delete.php',
    $uri === '/api/posts/report'               && $method === 'POST' => require 'api/posts/report.php',
    $uri === '/api/posts/upload-image'         && $method === 'POST' => require 'api/posts/upload_image.php',
    $uri === '/api/profile/aspirant'           && $method === 'GET'  => require 'api/profile/aspirant_get.php',
    $uri === '/api/profile/aspirant'           && $method === 'POST' => require 'api/profile/aspirant_update.php',
    $uri === '/api/decks/create'               && $method === 'POST' => require 'api/decks/create.php',
    $uri === '/api/decks/list'                 && $method === 'GET'  => require 'api/decks/list.php',
    $uri === '/api/decks/delete'               && $method === 'POST' => require 'api/decks/delete.php',
    $uri === '/api/decks/update'               && $method === 'POST' => require 'api/decks/update.php',
    $uri === '/api/cards/update'               && $method === 'POST' => require 'api/cards/update.php',
    $uri === '/api/cards/delete'               && $method === 'POST' => require 'api/cards/delete.php',
    $uri === '/api/cards/create'               && $method === 'POST' => require 'api/cards/create.php',
    $uri === '/api/cards/list'                 && $method === 'GET'  => require 'api/cards/list.php',
    $uri === '/api/boxes/create'               && $method === 'POST' => require 'api/boxes/create.php',
    $uri === '/api/boxes/list'                 && $method === 'GET'  => require 'api/boxes/list.php',
    $uri === '/api/boxes/detail'               && $method === 'GET'  => require 'api/boxes/detail.php',
    $uri === '/api/boxes/update'               && $method === 'POST' => require 'api/boxes/update.php',
    $uri === '/api/boxes/delete'               && $method === 'POST' => require 'api/boxes/delete.php',
    $uri === '/api/boxes/assign_deck'          && $method === 'POST' => require 'api/boxes/assign_deck.php',
    $uri === '/api/boxes/clone'                && $method === 'POST' => require 'api/boxes/clone.php',
    $uri === '/api/match/partners'             && $method === 'GET'  => require 'api/match/partners.php',
    $uri === '/api/match/search'               && $method === 'GET'  => require 'api/match/search.php',
    $uri === '/api/match/suggest'              && $method === 'GET'  => require 'api/match/suggest.php',
    $uri === '/api/match/request'              && $method === 'POST' => require 'api/match/request.php',
    $uri === '/api/match/respond'              && $method === 'POST' => require 'api/match/respond.php',
    $uri === '/api/dm/threads'                 && $method === 'GET'  => require 'api/dm/threads.php',
    $uri === '/api/dm/messages'                && $method === 'GET'  => require 'api/dm/messages.php',
    $uri === '/api/dm/send'                    && $method === 'POST' => require 'api/dm/send.php',
    $uri === '/api/dm/edit'                    && $method === 'POST' => require 'api/dm/edit.php',
    $uri === '/api/dm/delete'                  && $method === 'POST' => require 'api/dm/delete.php',
    $uri === '/api/dm/mute'                    && $method === 'POST' => require 'api/dm/mute.php',
    $uri === '/api/dm/upload-image'            && $method === 'POST' => require 'api/dm/upload_image.php',
    $uri === '/api/groups/create'              && $method === 'POST' => require 'api/groups/create.php',
    $uri === '/api/groups/list'                && $method === 'GET'  => require 'api/groups/list.php',
    $uri === '/api/groups/join'                && $method === 'POST' => require 'api/groups/join.php',
    $uri === '/api/groups/checkin'             && $method === 'POST' => require 'api/groups/checkin.php',
    $uri === '/api/groups/messages'            && $method === 'GET'  => require 'api/groups/messages.php',
    $uri === '/api/groups/send'                && $method === 'POST' => require 'api/groups/send.php',
    $uri === '/api/groups/upload-image'        && $method === 'POST' => require 'api/groups/upload_image.php',
    $uri === '/api/groups/poll-create'         && $method === 'POST' => require 'api/groups/poll_create.php',
    $uri === '/api/groups/poll-vote'           && $method === 'POST' => require 'api/groups/poll_vote.php',
    $uri === '/api/groups/poll-generate'       && $method === 'POST' => require 'api/groups/poll_generate.php',
    $uri === '/api/groups/poll'                && $method === 'GET'  => require 'api/groups/poll_get.php',
    $uri === '/api/groups/info'                && $method === 'GET'  => require 'api/groups/info.php',
    $uri === '/api/groups/avatar'              && $method === 'POST' => require 'api/groups/avatar.php',
    $uri === '/api/groups/search-users'        && $method === 'GET'  => require 'api/groups/search_users.php',
    $uri === '/api/groups/add-member'          && $method === 'POST' => require 'api/groups/add_member.php',
    $uri === '/api/groups/invite-reset'        && $method === 'POST' => require 'api/groups/invite_reset.php',
    $uri === '/api/ai/generate-flashcards'     && $method === 'POST' => require 'api/ai/generate_flashcards.php',
    $uri === '/api/ai/solve-doubt'             && $method === 'POST' => require 'api/ai/solve_doubt.php',
    $uri === '/api/ai/solve-photo'             && $method === 'POST' => require 'api/ai/solve_photo.php',
    $uri === '/api/ai/generate-deck'           && $method === 'POST' => require 'api/ai/generate_deck.php',
    $uri === '/api/ai/suggest-fields'          && $method === 'POST' => require 'api/ai/suggest_fields.php',
    $uri === '/api/ai/usage'                   && $method === 'GET'  => require 'api/ai/usage.php',
    $uri === '/api/payments/create-order'      && $method === 'POST' => require 'api/payments/create_order.php',
    $uri === '/api/payments/checkout'          && $method === 'GET'  => require 'api/payments/checkout.php',
    $uri === '/api/payments/verify-callback'   && ($method === 'POST' || $method === 'GET') => require 'api/payments/verify_callback.php',
    $uri === '/api/payments/verify'            && $method === 'POST' => require 'api/payments/verify.php',
    $uri === '/api/practice/log'               && $method === 'POST' => require 'api/practice/log.php',
    $uri === '/api/practice/history'           && $method === 'GET'  => require 'api/practice/history.php',
    $uri === '/api/chats/list'                 && $method === 'GET'  => require 'api/chats/list.php',
    $uri === '/api/chats/messages'             && $method === 'GET'  => require 'api/chats/messages.php',
    $uri === '/api/chats/rename'               && $method === 'POST' => require 'api/chats/rename.php',
    $uri === '/api/chats/delete'               && $method === 'POST' => require 'api/chats/delete.php',
    $uri === '/api/schedules/list'             && $method === 'GET'  => require 'api/schedules/list.php',
    $uri === '/api/schedules/create'           && $method === 'POST' => require 'api/schedules/create.php',
    $uri === '/api/schedules/update'           && $method === 'POST' => require 'api/schedules/update.php',
    $uri === '/api/schedules/delete'           && $method === 'POST' => require 'api/schedules/delete.php',
    $uri === '/api/schedules/run-due'          && $method === 'POST' => require 'api/schedules/run_due.php',
    $uri === '/api/notifications/list'         && $method === 'GET'  => require 'api/notifications/list.php',
    $uri === '/api/notifications/read'         && $method === 'POST' => require 'api/notifications/read.php',
    $uri === '/api/notifications/unread-count' && $method === 'GET'  => require 'api/notifications/unread_count.php',
    $uri === '/api/admin/login'                && $method === 'POST' => require 'api/admin/login.php',
    $uri === '/api/admin/stats'                && $method === 'GET'  => require 'api/admin/stats.php',
    $uri === '/api/admin/users'                && $method === 'GET'  => require 'api/admin/users.php',
    $uri === '/api/admin/user'                 && $method === 'GET'  => require 'api/admin/user.php',
    $uri === '/api/admin/user-update'          && $method === 'POST' => require 'api/admin/user_update.php',
    $uri === '/api/admin/list'                 && $method === 'GET'  => require 'api/admin/list.php',
    $uri === '/api/admin/contact-update'       && $method === 'POST' => require 'api/admin/contact_update.php',
    $uri === '/api/admin/post-update'          && $method === 'POST' => require 'api/admin/post_update.php',
    $uri === '/api/admin/comment-update'       && $method === 'POST' => require 'api/admin/comment_update.php',
    $uri === '/api/public/contact'             && $method === 'POST' => require 'api/public/contact.php',
    $uri === '/api/admin/system'               && $method === 'GET'  => require 'api/admin/system.php',
    $uri === '/health'                                          => sendSuccess([], 'Server is running'),
    default                                                          => sendError('Route not found', 404),
};
