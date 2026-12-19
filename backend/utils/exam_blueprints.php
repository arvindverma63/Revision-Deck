<?php
// Checked exam patterns and sections for popular exams. The syllabus AI must use these exactly and only fills in
// topics, so the structure students plan around is never invented. Patterns change: review when new notifications
// come out. Exams not listed here get a search-grounded/AI syllabus marked as "check the official notification".

const EXAM_BLUEPRINTS = [
    'up-police-constable' => [
        'match'   => '/\b(up|uttar pradesh)\s*police\b(?!.*\b(si|sub[ -]?inspector|asi)\b)/i',
        'name'    => 'UP Police Constable',
        'body'    => 'Uttar Pradesh Police Recruitment and Promotion Board (UPPRPB)',
        'pattern' => ['Written exam: 150 MCQs, 300 marks (2 marks each), 2 hours',
                      'Negative marking: 0.5 mark for each wrong answer',
                      'Then document verification and physical standard test, and a physical efficiency test (qualifying)'],
        'sections' => ['General Knowledge' => '38 questions', 'General Hindi' => '37 questions',
                       'Numerical & Mental Ability' => '38 questions', 'Mental Aptitude, IQ & Reasoning' => '37 questions'],
    ],
    'ssc-cgl' => [
        'match'   => '/\bssc\s*cgl\b|combined graduate level|^ssc$/i',
        'name'    => 'SSC CGL',
        'body'    => 'Staff Selection Commission (SSC)',
        'pattern' => ['Tier 1: 100 MCQs, 200 marks, 60 minutes, 0.5 negative marking',
                      'Tier 2: Paper I (Maths, Reasoning, English, General Awareness, Computer, Data Entry Speed Test); Paper II for specific posts'],
        'sections' => ['Quantitative Aptitude' => 'Tier 1: 25 questions', 'General Intelligence & Reasoning' => 'Tier 1: 25 questions',
                       'English Comprehension' => 'Tier 1: 25 questions', 'General Awareness' => 'Tier 1: 25 questions',
                       'Computer Knowledge' => 'Tier 2'],
    ],
    'ssc-chsl' => [
        'match'   => '/\bssc\s*chsl\b|higher secondary level/i',
        'name'    => 'SSC CHSL',
        'body'    => 'Staff Selection Commission (SSC)',
        'pattern' => ['Tier 1: 100 MCQs, 200 marks, 60 minutes, 0.5 negative marking',
                      'Tier 2: Maths, Reasoning, English, General Awareness, Computer and a skill/typing test'],
        'sections' => ['Quantitative Aptitude' => 'Tier 1: 25 questions', 'General Intelligence & Reasoning' => 'Tier 1: 25 questions',
                       'English Language' => 'Tier 1: 25 questions', 'General Awareness' => 'Tier 1: 25 questions',
                       'Computer Knowledge' => 'Tier 2'],
    ],
    'ssc-gd' => [
        'match'   => '/\bssc\s*gd\b|gd constable/i',
        'name'    => 'SSC GD Constable',
        'body'    => 'Staff Selection Commission (SSC)',
        'pattern' => ['Computer-based exam: 80 MCQs, 160 marks, 60 minutes, 0.25 negative marking',
                      'Then physical efficiency and standard tests and a medical exam'],
        'sections' => ['General Intelligence & Reasoning' => '20 questions', 'General Knowledge & General Awareness' => '20 questions',
                       'Elementary Mathematics' => '20 questions', 'English / Hindi' => '20 questions'],
    ],
    'ibps-po' => [
        'match'   => '/\b(ibps|sbi)?\s*(bank\s*po|po\b|probationary officer)/i',
        'name'    => 'Bank PO (IBPS / SBI)',
        'body'    => 'IBPS / State Bank of India',
        'pattern' => ['Prelims: 100 MCQs, 100 marks, 60 minutes (sectional timing), 0.25 negative marking',
                      'Mains: Reasoning & Computer Aptitude, Data Analysis & Interpretation, General/Economy/Banking Awareness, English, plus a descriptive paper',
                      'Then interview'],
        'sections' => ['Reasoning Ability' => 'Prelims: 35 questions', 'Quantitative Aptitude' => 'Prelims: 35 questions',
                       'English Language' => 'Prelims: 30 questions', 'General, Economy & Banking Awareness' => 'Mains',
                       'Computer Aptitude' => 'Mains', 'Descriptive Writing' => 'Mains: letter and essay'],
    ],
    'rrb-ntpc' => [
        'match'   => '/\brrb\s*ntpc\b|\bntpc\b/i',
        'name'    => 'RRB NTPC',
        'body'    => 'Railway Recruitment Boards (RRB)',
        'pattern' => ['CBT 1: 100 MCQs, 90 minutes, 1/3 negative marking',
                      'CBT 2: 120 MCQs, 90 minutes, then typing or aptitude test depending on the post'],
        'sections' => ['Mathematics' => 'CBT 1: 30 questions', 'General Intelligence & Reasoning' => 'CBT 1: 30 questions',
                       'General Awareness' => 'CBT 1: 40 questions'],
    ],
    'jee-main' => [
        'match'   => '/\bjee\b/i',
        'name'    => 'JEE Main',
        'body'    => 'National Testing Agency (NTA)',
        'pattern' => ['75 questions, 300 marks, 3 hours',
                      'Each subject: 20 MCQs and 5 numerical-value questions; +4 for correct, -1 for a wrong answer'],
        'sections' => ['Physics' => '25 questions, 100 marks', 'Chemistry' => '25 questions, 100 marks', 'Mathematics' => '25 questions, 100 marks'],
    ],
    'neet-ug' => [
        'match'   => '/\bneet\b(?!\s*pg)/i',
        'name'    => 'NEET UG',
        'body'    => 'National Testing Agency (NTA)',
        'pattern' => ['180 MCQs, 720 marks, 3 hours', '+4 for correct, -1 for a wrong answer', 'Syllabus based on NCERT Class 11 and 12'],
        'sections' => ['Physics' => '45 questions', 'Chemistry' => '45 questions', 'Botany' => '45 questions', 'Zoology' => '45 questions'],
    ],
    'upsc-cse' => [
        'match'   => '/\bupsc\b|civil services|\bias\b/i',
        'name'    => 'UPSC Civil Services',
        'body'    => 'Union Public Service Commission (UPSC)',
        'pattern' => ['Prelims GS Paper I: 100 MCQs, 200 marks, 2 hours, 1/3 negative marking',
                      'Prelims CSAT (Paper II): 80 MCQs, 200 marks, qualifying (33%)',
                      'Mains: Essay, GS I-IV, optional (2 papers) and two qualifying language papers; then personality test'],
        'sections' => ['History & Culture' => 'Prelims + GS I', 'Geography' => 'Prelims + GS I', 'Polity & Governance' => 'Prelims + GS II',
                       'International Relations' => 'GS II', 'Economy' => 'Prelims + GS III', 'Environment & Ecology' => 'Prelims + GS III',
                       'Science & Technology' => 'Prelims + GS III', 'Internal Security & Disaster Management' => 'GS III',
                       'Ethics, Integrity & Aptitude' => 'GS IV', 'Current Affairs' => 'Prelims + Mains',
                       'CSAT (Aptitude)' => 'Prelims Paper II', 'Essay' => 'Mains'],
    ],
    'gate-cse' => [
        'match'   => '/\bgate\b.*\b(cs|cse|computer|it)\b|\bgate\b$/i',
        'name'    => 'GATE Computer Science (CS)',
        'body'    => 'IISc / IITs (rotating organising institute)',
        'pattern' => ['65 questions, 100 marks, 3 hours: MCQ, MSQ and numerical-answer (NAT) types',
                      'General Aptitude: 15 marks; Engineering Mathematics and core CS: 85 marks',
                      'Negative marking only on MCQs (1/3 or 2/3 of the marks); none on MSQ or NAT'],
        'sections' => ['General Aptitude' => '15 marks', 'Engineering Mathematics' => '~13 marks', 'Discrete Mathematics' => '',
                       'Digital Logic' => '', 'Computer Organization & Architecture' => '', 'Programming & Data Structures' => '',
                       'Algorithms' => '', 'Theory of Computation' => '', 'Compiler Design' => '', 'Operating Systems' => '',
                       'Databases' => '', 'Computer Networks' => ''],
    ],
    'ca-foundation' => [
        'match'   => '/\bca\b(?!.*\b(inter|final)\b)|chartered accountan/i',
        'name'    => 'CA Foundation',
        'body'    => 'Institute of Chartered Accountants of India (ICAI)',
        'pattern' => ['4 papers of 100 marks each',
                      'Papers 1 and 2 are subjective (3 hours each); papers 3 and 4 are objective MCQs (2 hours each, 0.25 negative marking)',
                      'Pass: 40% in each paper and 50% overall'],
        'sections' => ['Accounting' => 'Paper 1 (subjective)', 'Business Laws' => 'Paper 2 (subjective)',
                       'Quantitative Aptitude' => 'Paper 3: Business Maths, Logical Reasoning, Statistics',
                       'Business Economics' => 'Paper 4'],
    ],
];

/** The checked blueprint for an exam name, or null. */
function examBlueprint(string $exam): ?array {
    foreach (EXAM_BLUEPRINTS as $key => $b) {
        if (preg_match($b['match'], trim($exam))) return $b + ['key' => $key];
    }
    return null;
}
