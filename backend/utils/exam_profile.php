<?php
/**
 * The student's exam, and what fits it: whether it tests current affairs, its syllabus topics (from the shared
 * AI syllabus or the checked blueprints) and its negative marking. Used so every feature follows the chosen exam.
 */
require_once __DIR__ . '/exam_blueprints.php';

/** Full exam name with the branch, e.g. "GATE Computer Science". '' when not chosen or "Other". */
function studentExam(array $profile): string {
    $exam = trim((string) ($profile['exam'] ?? ''));
    if ($exam === '' || strcasecmp($exam, 'other') === 0) return '';
    $branch = trim((string) ($profile['branch'] ?? ''));
    if ($branch !== '' && stripos($exam, $branch) === false) $exam .= " $branch";
    return $exam;
}

/** Same key the syllabus feature uses for exam_syllabi. */
function examSlug(string $exam, int $max = 80): string {
    $k = trim(preg_replace('/[^a-z0-9\p{L}]+/u', '-', mb_strtolower($exam)), '-');
    return mb_substr($k !== '' ? $k : 'x', 0, $max);
}

/** Exams whose papers have a current-affairs / general-awareness section. */
function examHasCurrentAffairs(string $exam): bool {
    return (bool) preg_match('/upsc|ias|ips|civil serv|psc|ssc|bank|ibps|sbi|rbi|cds|nda|afcat|rail|rrb|ntpc|police|constable|'
        . 'si\b|cuet|clat|patwari|lekhpal|tet|ctet|vyapam|army|navy|air ?force|agniveer|defence/i', $exam);
}

/** Current-affairs question style: deeper UPSC/state PSC style, or short one-liners (SSC, banking, railway, police). */
function examCurrentAffairsStyle(string $exam): string {
    return preg_match('/upsc|ias|ips|civil serv|psc/i', $exam) ? 'upsc' : 'ssc';
}

/** Negative marking per question as a fraction of its marks (shown on PDFs and results). */
function examNegative(string $exam): float {
    return match (true) {
        (bool) preg_match('/upsc|ias|gate|psc/i', $exam)          => 1 / 3,
        (bool) preg_match('/police|constable|up ?si/i', $exam)    => 0.5,
        (bool) preg_match('/cat\b|jee|neet|ssc|bank|ibps|rrb|rail/i', $exam) => 0.25,
        default                                                    => 0.25,
    };
}

/**
 * Syllabus subjects for the exam: [['name' => ..., 'weight' => ..., 'topics' => [names]]].
 * Uses the shared AI syllabus once a student of this exam has opened it, else the checked blueprint sections.
 */
function examSubjects(PDO $db, string $exam): array {
    if ($exam === '') return [];
    try {
        $st = $db->prepare('SELECT syllabus FROM exam_syllabi WHERE exam_key = ?');
        $st->execute([examSlug($exam)]);
        $syl = json_decode((string) $st->fetchColumn(), true);
    } catch (Throwable $e) {
        $syl = null;
    }
    $out = [];
    foreach ((array) ($syl['subjects'] ?? []) as $s) {
        if (!is_array($s) || trim((string) ($s['name'] ?? '')) === '') continue;
        $out[] = [
            'name'   => (string) $s['name'],
            'weight' => (string) ($s['weight'] ?? ''),
            'topics' => array_values(array_filter(array_map(fn($t) => is_array($t) ? (string) ($t['name'] ?? '') : (string) $t,
                (array) ($s['topics'] ?? [])))),
        ];
    }
    if ($out) return $out;
    $bp = examBlueprint($exam);
    foreach ((array) ($bp['sections'] ?? []) as $name => $weight) { // name => weight
        if (is_string($name) && $name !== '') $out[] = ['name' => $name, 'weight' => (string) $weight, 'topics' => []];
    }
    return $out;
}

/** One line for AI prompts: the exam's sections, so plans and quizzes stay inside this exam's syllabus. */
function examSyllabusLine(array $subjects): string {
    if (!$subjects) return '';
    return 'Syllabus sections of this exam: ' . implode('; ', array_map(
        fn($s) => $s['name'] . ($s['weight'] !== '' ? " ({$s['weight']})" : '')
            . ($s['topics'] ? ': ' . implode(', ', array_slice($s['topics'], 0, 8)) : ''),
        $subjects)) . '. Use only these subjects; never add subjects from other exams.';
}
