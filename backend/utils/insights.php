<?php
/**
 * Weak-topic report (from mock tests + flashcard practice) and the weekly AI study plan.
 */
require_once __DIR__ . '/ai.php';

/** Accuracy per topic over the last 60 days, weakest first. */
function computeTopicStats(PDO $db, string $uid): array {
    $topics = [];
    $add = function (string $name, string $source, int $attempted, int $correct, ?string $last) use (&$topics) {
        $key = mb_strtolower(trim($name));
        if ($key === '' || $attempted <= 0) return;
        $topics[$key] ??= ['topic' => trim($name), 'sources' => [], 'attempted' => 0, 'correct' => 0, 'last_seen' => null];
        $topics[$key]['attempted'] += $attempted;
        $topics[$key]['correct']   += $correct;
        $topics[$key]['sources'][$source] = true;
        if ($last && ($topics[$key]['last_seen'] === null || $last > $topics[$key]['last_seen'])) $topics[$key]['last_seen'] = $last;
    };

    try {
        $st = $db->prepare("SELECT topic_stats, submitted_at FROM mock_tests
                            WHERE user_id = ? AND status = 'submitted' AND submitted_at > UTC_TIMESTAMP() - INTERVAL 60 DAY");
        $st->execute([$uid]);
        foreach ($st->fetchAll() as $r) {
            foreach (json_decode((string) $r['topic_stats'], true) ?: [] as $t) {
                $add((string) $t['topic'], 'mock', (int) $t['attempted'], (int) $t['correct'], $r['submitted_at']);
            }
        }
    } catch (PDOException $e) {
        // mock_tests not migrated yet
    }

    $st = $db->prepare(
        "SELECT d.title, SUM(ps.known) AS known, SUM(ps.total) AS total, MAX(ps.created_at) AS last
         FROM practice_sessions ps JOIN decks d ON d.id = ps.deck_id
         WHERE ps.user_id = ? AND ps.created_at > UTC_TIMESTAMP() - INTERVAL 60 DAY
         GROUP BY ps.deck_id, d.title"
    );
    $st->execute([$uid]);
    foreach ($st->fetchAll() as $r) {
        $add((string) $r['title'], 'flashcards', (int) $r['total'], (int) $r['known'], $r['last']);
    }

    $list = [];
    foreach ($topics as $t) {
        if ($t['attempted'] < 3) continue;
        $list[] = [
            'topic'     => mb_substr($t['topic'], 0, 80),
            'accuracy'  => (int) round(100 * $t['correct'] / $t['attempted']),
            'attempted' => $t['attempted'],
            'correct'   => $t['correct'],
            'sources'   => array_keys($t['sources']),
            'last_seen' => $t['last_seen'] ? gmdate('Y-m-d\TH:i:s\Z', strtotime($t['last_seen'] . ' UTC')) : null,
        ];
    }
    usort($list, fn($a, $b) => $a['accuracy'] <=> $b['accuracy'] ?: $b['attempted'] <=> $a['attempted']);
    return $list;
}

function weakTopicNames(array $stats, array $profile, int $n = 6): array {
    $weak = array_map(fn($t) => $t['topic'], array_filter($stats, fn($t) => $t['accuracy'] < 70));
    $weak = array_merge($weak, $profile['weak_subjects'] ?? []);
    return array_slice(array_values(array_unique(array_filter($weak))), 0, $n);
}

