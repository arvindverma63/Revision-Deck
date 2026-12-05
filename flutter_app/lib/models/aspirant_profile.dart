const kExamSubjects = <String, List<String>>{
  'GATE': [
    'Engineering Mathematics', 'General Aptitude', 'Programming & DS', 'Algorithms', 'Operating Systems',
    'DBMS', 'Computer Networks', 'Theory of Computation', 'Compiler Design', 'Digital Logic', 'COA',
  ],
  'JEE': ['Physics', 'Chemistry', 'Mathematics'],
  'NEET': ['Physics', 'Chemistry', 'Botany', 'Zoology'],
  'UPSC': [
    'History', 'Geography', 'Polity', 'Economy', 'Environment', 'Science & Tech', 'Ethics', 'CSAT',
    'Current Affairs', 'Essay',
  ],
  'SSC': ['Quantitative Aptitude', 'Reasoning', 'English', 'General Awareness'],
  'CA': ['Accounting', 'Law', 'Taxation', 'Audit', 'Costing', 'Financial Management', 'Economics'],
};

const kPrepStages = {
  'starting': 'Just starting',
  'learning': 'Learning concepts',
  'revising': 'Revising',
  'mock_tests': 'Taking mock tests',
};

const kAiLanguages = {
  'english': 'English',
  'hinglish': 'Hinglish',
  'hindi': 'हिंदी (Hindi)',
};

String branchHint(String exam) => switch (exam) {
      'GATE' => 'e.g. Computer Science, Mechanical',
      'UPSC' => 'e.g. Optional: Sociology',
      'CA' => 'e.g. Foundation, Inter, Final',
      'JEE' => 'e.g. Mains, Advanced',
      _ => 'Optional',
    };

class AspirantProfile {
  String branch;
  int attempt;
  double dailyHours;
  String prepStage;
  List<String> strongSubjects;
  List<String> weakSubjects;
  String goal;
  String language;

  AspirantProfile({
    this.branch = '',
    this.attempt = 1,
    this.dailyHours = 4,
    this.prepStage = 'learning',
    List<String>? strongSubjects,
    List<String>? weakSubjects,
    this.goal = '',
    this.language = 'english',
  })  : strongSubjects = strongSubjects ?? [],
        weakSubjects = weakSubjects ?? [];

  factory AspirantProfile.fromJson(Map<String, dynamic> j) => AspirantProfile(
        branch: (j['branch'] ?? '') as String,
        attempt: (j['attempt'] as num?)?.toInt() ?? 1,
        dailyHours: double.tryParse('${j['daily_hours']}') ?? 4,
        prepStage: (j['prep_stage'] ?? 'learning') as String,
        strongSubjects: List<String>.from(j['strong_subjects'] ?? const []),
        weakSubjects: List<String>.from(j['weak_subjects'] ?? const []),
        goal: (j['goal'] ?? '') as String,
        language: (j['language'] ?? 'english') as String,
      );

  Map<String, dynamic> toJson() => {
        'branch': branch,
        'attempt': attempt,
        'daily_hours': dailyHours,
        'prep_stage': prepStage,
        'strong_subjects': strongSubjects,
        'weak_subjects': weakSubjects,
        'goal': goal,
        'language': language,
      };

  AspirantProfile copy() => AspirantProfile.fromJson(toJson()..['daily_hours'] = '$dailyHours');

  /// Share of the personalisation fields the student has filled in (0–1).
  double get completeness {
    final filled = [
      branch.isNotEmpty,
      weakSubjects.isNotEmpty,
      strongSubjects.isNotEmpty,
      goal.isNotEmpty,
      true, // attempt, stage, hours and language always have a value
    ].where((f) => f).length;
    return filled / 5;
  }

  bool get isPersonalised => weakSubjects.isNotEmpty || strongSubjects.isNotEmpty || goal.isNotEmpty;
}
