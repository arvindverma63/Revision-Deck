<?php
require_once __DIR__ . '/ai.php';
require_once __DIR__ . '/boxes.php';

const DECK_LEVELS = ['easy', 'medium', 'hard', 'mixed'];

function levelInstruction(string $level): string {
    return match ($level) {
        'easy'  => 'Difficulty: EASY. Definitions, key terms, core facts and simple one-step recall to build basics.',
        'hard'  => 'Difficulty: HARD (previous-year-paper level). At least half the cards must be problems with given '
                 . 'values to compute (numericals) or multi-step reasoning; the rest are tricky conceptual traps, edge '
                 . 'cases or "which statement is FALSE" style checks. Do NOT ask plain "What is X?" or "Explain X" '
                 . 'definition questions. Answers give the final result plus the key step in one or two lines.',
        'mixed' => 'Difficulty: MIXED. About one third easy recall, one third conceptual "why/how" questions, and one '
                 . 'third hard exam-level problems or numericals with the key step in the answer.',
        default => 'Difficulty: MEDIUM. Conceptual "why/how/compare" questions and standard one- or two-step '
                 . 'exam-style problems; avoid pure definitions.',
    };
}

/**
 * Generates flashcards with Groq (falls back to Gemini).
 * @return array<int, array{question: string, answer: string}>
 * @throws RuntimeException with a user-presentable message
 */
function generateCards(array $profile, string $exam, string $topic, string $notes, int $quantity, string $level,
                       ?string $language = null): array {
    $language = in_array($language, AI_LANGUAGES, true) ? $language : ($profile['language'] ?? 'english');
    $quantity = max(5, min(30, $quantity));
    $context  = aspirantContext($profile, $exam);

    $source = match (true) {
        $topic !== '' && $notes !== '' =>
            "Create $quantity flashcards on the topic \"$topic\", using this study material as the main source:\n"
            . mb_substr($notes, 0, 12000),
        $notes !== '' =>
            "Create $quantity flashcards from the following study material:\n" . mb_substr($notes, 0, 12000),
        default =>
            "Create $quantity flashcards covering the most exam-relevant concepts of this topic: $topic",
    };

    $prompt = "You are an expert exam-prep author for Indian $exam aspirants.\n"
        . ($context !== '' ? "$context\n" : '')
        . levelInstruction($level) . "\n"
        . cardLanguageInstruction($language) . "\n"
        . "$source\n\n"
        . 'Rules: no duplicate questions; each question tests one idea; answers are accurate and under 60 words; '
        . 'plain text only (no markdown, HTML or LaTeX). '
        . 'Return ONLY JSON in this exact shape: {"cards": [{"question": "...", "answer": "..."}]}';

    $prompt .= "\nYou MUST return exactly $quantity cards.";
    $effort = $level === 'easy' ? 'low' : 'medium';
    $err = null;
    $ask = function (string $p) use ($effort, &$err): array {
        try {
            $cards = parseFlashcards(groqChat([
                ['role' => 'system', 'content' => 'You output only valid JSON.'],
                ['role' => 'user', 'content' => $p],
            ], 6000, true, $effort));
            if ($cards) return $cards;
        } catch (RuntimeException $e) {
            $err = $e->getMessage();
        }
        try {
            return parseFlashcards(geminiText($p));
        } catch (RuntimeException $e) {
            return []; // keep the Groq error: it is the primary provider
        }
    };

    $cards = uniqueCards($ask($prompt));
    if (!$cards) {
        throw new RuntimeException($err ?? 'AI did not return valid flashcards. Try a more specific topic.');
    }

    // Models often stop a few short (e.g. 18 of 20) or repeat a question: top up the missing ones.
    for ($round = 0; $round < 2 && count($cards) < $quantity; $round++) {
        $missing = $quantity - count($cards);
        $have = implode("\n", array_map(fn($c) => '- ' . $c['question'], $cards));
        $more = $ask($prompt . "\n\nThese questions already exist, do NOT repeat or rephrase them:\n$have\n"
            . "Now return exactly $missing NEW cards in the same JSON shape.");
        $cards = uniqueCards(array_merge($cards, $more));
    }
    return array_slice($cards, 0, $quantity);
}

/** Drops cards whose question repeats an earlier one (case/punctuation-insensitive). */
function uniqueCards(array $cards): array {
    $seen = [];
    $out  = [];
    foreach ($cards as $c) {
        $key = preg_replace('/[^\p{L}\p{N}]+/u', '', mb_strtolower($c['question'], 'UTF-8'));
        if ($key === '' || isset($seen[$key])) continue;
        $seen[$key] = true;
        $out[] = $c;
    }
    return $out;
}

function createDeckWithCards(PDO $db, string $uid, string $title, string $exam, string $subject, array $cards, string $level): int {
    $cards = array_slice($cards, 0, MAX_CARDS_PER_DECK);
    $difficulty = in_array($level, ['easy', 'medium', 'hard'], true) ? $level : 'medium';
    $db->beginTransaction();
    try {
        $db->prepare('INSERT INTO decks (user_id, title, exam, subject, is_public, card_count) VALUES (?, ?, ?, ?, 0, ?)')
           ->execute([$uid, mb_substr($title, 0, 200), $exam, mb_substr($subject, 0, 100), count($cards)]);
        $deckId = (int) $db->lastInsertId();
        $stmt = $db->prepare('INSERT INTO cards (deck_id, question, answer, difficulty) VALUES (?, ?, ?, ?)');
        foreach ($cards as $c) {
            $stmt->execute([$deckId, $c['question'], $c['answer'], $difficulty]);
        }
        $db->commit();
        return $deckId;
    } catch (Throwable $e) {
        $db->rollBack();
        throw $e;
    }
}

function addNotification(PDO $db, string $uid, string $type, string $title, string $body = '', ?int $deckId = null): void {
    $db->prepare('INSERT INTO notifications (user_id, type, title, body, deck_id, created_at) VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())')
       ->execute([$uid, $type, mb_substr($title, 0, 200), mb_substr($body, 0, 500), $deckId]);
}

/**
 * Validates schedule fields shared by create and update.
 * @return array{fields: array<string, mixed>, next_run_at: string}
 */
function parseScheduleInput(array $input): array {
    $topic = mb_substr(trim((string) ($input['topic'] ?? '')), 0, 200);
    if ($topic === '') {
        sendError('Enter a topic for your scheduled deck');
    }
    $frequency = ($input['frequency'] ?? '') === 'weekly' ? 'weekly' : 'daily';
    $fields = [
        'topic'      => $topic,
        'exam'       => mb_substr(trim((string) ($input['exam'] ?? '')), 0, 50),
        'notes'      => mb_substr(trim((string) ($input['notes'] ?? '')), 0, 12000),
        'quantity'   => max(5, min(30, (int) ($input['quantity'] ?? 10))),
        'level'      => in_array($input['level'] ?? '', DECK_LEVELS, true) ? $input['level'] : 'medium',
        'language'   => in_array($input['language'] ?? '', AI_LANGUAGES, true) ? $input['language'] : 'english',
        'frequency'  => $frequency,
        'local_time' => preg_match('/^\d{2}:\d{2}$/', (string) ($input['local_time'] ?? '')) ? $input['local_time'] : '19:00',
        'weekday'    => $frequency === 'weekly' ? max(1, min(7, (int) ($input['weekday'] ?? 1))) : null,
    ];

    try {
        $first = new DateTime((string) ($input['first_run_at'] ?? 'now'));
    } catch (Exception $e) {
        sendError('first_run_at must be an ISO date-time');
    }
    $first->setTimezone(new DateTimeZone('UTC'));
    $next = $first->format('Y-m-d H:i:s');
    if ($first <= new DateTime('now', new DateTimeZone('UTC'))) {
        $next = nextRunAfterNow($next, $frequency);
    }
    return ['fields' => $fields, 'next_run_at' => $next];
}

/** Shown as the deck subtitle, so scheduled decks on the same topic stay distinguishable. */
function deckSubtitle(string $level): string {
    return ucfirst($level) . ' · ' . gmdate('j M');
}

/** Advances a UTC run time by whole days/weeks until it is in the future (keeps the time of day). */
function nextRunAfterNow(string $currentUtc, string $frequency): string {
    $tz   = new DateTimeZone('UTC');
    $next = new DateTime($currentUtc, $tz);
    $now  = new DateTime('now', $tz);
    $step = $frequency === 'weekly' ? '+7 days' : '+1 day';
    do {
        $next->modify($step);
    } while ($next <= $now);
    return $next->format('Y-m-d H:i:s');
}

/** Runs due schedules (optionally for one user). Returns the number of decks generated. */
function runDueSchedules(PDO $db, ?string $uid, int $limit): int {
    $sql = 'SELECT * FROM deck_schedules WHERE active = 1 AND next_run_at <= UTC_TIMESTAMP()'
         . ($uid !== null ? ' AND user_id = ?' : '')
         . ' ORDER BY next_run_at LIMIT ' . max(1, $limit);
    $stmt = $db->prepare($sql);
    $stmt->execute($uid !== null ? [$uid] : []);

    $generated = 0;
    foreach ($stmt->fetchAll() as $s) {
        // Claim the run by advancing next_run_at first, so concurrent requests can't double-generate.
        $claim = $db->prepare('UPDATE deck_schedules SET next_run_at = ? WHERE id = ? AND next_run_at = ?');
        $claim->execute([nextRunAfterNow($s['next_run_at'], $s['frequency']), $s['id'], $s['next_run_at']]);
        if ($claim->rowCount() !== 1) continue;

        $label = $s['frequency'] === 'weekly' ? 'weekly' : 'daily';
        try {
            $profile = loadAspirant($db, $s['user_id']);
            $cards   = generateCards($profile, $s['exam'], $s['topic'], (string) ($s['notes'] ?? ''),
                                     (int) $s['quantity'], $s['level'], $s['language'] ?? null);
            $deckId  = createDeckWithCards($db, $s['user_id'], $s['topic'], $s['exam'],
                                           deckSubtitle($s['level']), $cards, $s['level']);
            $db->prepare('UPDATE deck_schedules SET last_run_at = UTC_TIMESTAMP(), last_deck_id = ? WHERE id = ?')
               ->execute([$deckId, $s['id']]);
            addNotification($db, $s['user_id'], 'deck_ready', "Your $label deck is ready",
                count($cards) . " {$s['level']} cards on {$s['topic']}. Tap to practise now.", $deckId);
            $generated++;
        } catch (Throwable $e) {
            addNotification($db, $s['user_id'], 'error', "Couldn't create your $label deck",
                "{$s['topic']}: " . $e->getMessage() . ' Use "Generate now" to try again.');
        }
    }
    return $generated;
}
