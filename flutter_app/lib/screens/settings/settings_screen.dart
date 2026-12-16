import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/ai_quota.dart';
import '../../services/api_cache.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/notification_service.dart';
import '../../utils/image_presets.dart';
import '../../app_theme.dart';
import '../prep/prep_widgets.dart';
import '../../widgets/pro_widgets.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/chat_wallpaper.dart';
import 'chat_wallpaper_screen.dart';
import '../../widgets/story_widgets.dart';
import '../onboarding/onboarding_screen.dart';
import '../onboarding/vibe_check_screen.dart';
import '../profile/aspirant_profile_screen.dart';
import '../ai/deck_builder_screen.dart';
import '../history/practice_history_screen.dart';
import '../notifications/notifications_screen.dart';

const _kAppVersion = '1.0.0';

String _cap(String? s) => (s == null || s.isEmpty) ? '' : '${s[0].toUpperCase()}${s.substring(1)}';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _me;
  String? _error;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Registers this phone for push again, then asks the server to send it a test notification.
  Future<void> _testPush() async {
    final api = context.read<ApiService>();
    showTgSnack(context, 'Sending a test notification…');
    String title;
    String body;
    try {
      await NotificationService.instance.registerPush(api);
      final res = await api.post('/users/push-check', {});
      final d = Map<String, dynamic>.from(res.data['data'] as Map);
      if (d['sent'] == true) {
        title = 'Test sent ✅';
        body = 'You should see it in a few seconds. Notifications also arrive when the app is closed.';
      } else if (d['server_configured'] != true || d['server_auth_ok'] != true) {
        title = 'Not available yet';
        body = "Notifications aren't set up on our server yet. We're on it.";
      } else if (d['device_registered'] != true) {
        title = 'Notifications are off';
        body = 'Allow notifications for RevisionDeck in your phone settings, then try again.';
      } else {
        title = "Couldn't send";
        body = 'Please try again in a minute.';
      }
    } catch (e) {
      title = "Couldn't send";
      body = apiErrorMessage(e);
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _changePhoto() async {
    if (_uploadingAvatar) return;
    final picker = ImagePicker();
    ImageSource? source;
    await showTgActions(
      context,
      title: 'Profile photo',
      actions: [
        TgAction(Icons.photo_library_outlined, 'Choose from gallery', () => source = ImageSource.gallery),
        TgAction(Icons.photo_camera_outlined, 'Take a photo', () => source = ImageSource.camera),
      ],
    );
    if (source == null || !mounted) return;
    XFile? file;
    try {
      file = await pickOptimizedImage(picker, source!, ImageUploadUse.avatar);
    } catch (_) {
      if (mounted) showTgSnack(context, 'Could not open image picker.');
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _uploadingAvatar = true);
    try {
      await ChatService().uploadAvatar(context.read<ApiService>(), file.path);
      await _load(refresh: true);
      if (mounted) showTgSnack(context, 'Profile photo updated');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _load({bool refresh = false}) async {
    try {
      final me = await context.read<ApiService>().me(refresh: refresh);
      if (mounted) {
        setState(() {
          _me = me;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  Future<void> _update(Map<String, dynamic> fields) async {
    try {
      await context.read<ApiService>().post('/users/update', fields);
      await _load(refresh: true);
      if (mounted) showTgSnack(context, 'Saved');
    } catch (e) {
      if (mounted) showTgSnack(context, apiErrorMessage(e));
    }
  }

  Future<void> _editText(String field, String title, {TextCapitalization cap = TextCapitalization.words}) async {
    final v = await promptTgText(context, title: title, initial: '${_me?[field] ?? ''}', capitalization: cap);
    if (v == null || v == '${_me?[field] ?? ''}') return;
    if (field == 'name' && v.isEmpty) {
      if (mounted) showTgSnack(context, 'Name can\'t be empty');
      return;
    }
    _update({field: v});
  }

  Future<void> _openPreferences() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Study preferences')),
          body: VibeCheckScreen(
            showIntro: false,
            buttonLabel: 'Save',
            initialStyle: _me?['study_style'] as String?,
            initialTime: _me?['study_time'] as String?,
            initialLevel: _me?['level'] as String?,
            onComplete: () => Navigator.pop(ctx),
          ),
        ),
      ),
    );
    _load(refresh: true);
  }

  Future<void> _logout() async {
    final ok = await confirmTg(
      context,
      title: 'Log out',
      message: 'Are you sure you want to log out of RevisionDeck?',
      confirmLabel: 'Log out',
      danger: true,
    );
    if (!ok) return;
    await ApiService.setDemoSession(null);
    await ApiService.setTestMode(false);
    ApiService.clearSession();
    await ApiCache.clear(); // saved data belongs to this account
    try {
      await AuthService().signOut();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OnboardingScreen()),
      (_) => false,
    );
  }

  Future<void> _requestDeletion() async {
    final ok = await confirmTg(
      context,
      title: 'Delete account',
      message: 'Your account, decks, chats and progress will be permanently deleted within 30 days. '
          'Send the request from the contact page using the email you sign in with.',
      confirmLabel: 'Continue',
      danger: true,
    );
    if (ok && mounted) openWebsitePage(context, '/contact?topic=account');
  }

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final name = (me?['name'] as String?)?.trim() ?? '';
    final avatarUrl = (me?['avatar_url'] as String?)?.trim() ?? '';
    final phone = (me?['phone'] as String?) ?? '';
    final email = (me?['email'] as String?) ?? '';
    final exam = (me?['exam'] as String?) ?? '';
    final year = me?['target_year'];
    final city = (me?['city'] as String?) ?? '';
    final streak = (me?['streak'] as num?)?.toInt() ?? 0;

    return Scaffold(
      backgroundColor: context.tg.bg,
      appBar: AppBar(title: const Text('Settings')),
      body: RefreshIndicator(
        color: kPrimary,
        onRefresh: () => _load(refresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              decoration: BoxDecoration(
                color: context.tg.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.tg.divider),
              ),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _changePhoto,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        TgAvatar(
                          name: name.isEmpty ? '?' : name,
                          size: 64,
                          imageUrl: avatarUrl.isEmpty ? null : avatarUrl,
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: kPrimary,
                              shape: BoxShape.circle,
                              border: Border.all(color: context.tg.surface, width: 2),
                            ),
                            child: _uploadingAvatar
                                ? const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.camera_alt, size: 12, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          me == null ? (_error != null ? 'Profile unavailable' : 'Loading…') : (name.isEmpty ? 'Add your name' : name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tgStyle(19, w: FontWeight.w700, color: context.tg.text),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          ApiService.testMode
                              ? 'Test account'
                              : (email.isNotEmpty ? email : (phone.isNotEmpty ? phone : 'Online')),
                          style: tgStyle(14, color: context.tg.sub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null && me == null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TgInlineError(_error!),
                    TextButton(onPressed: () => _load(refresh: true), child: const Text('Try again')),
                  ],
                ),
              ),
            if (me != null) ...[
              TgSection(
                header: 'Account',
                children: [
                  TgSettingsRow(
                    icon: Icons.person_outline,
                    title: name.isEmpty ? 'Add your name' : name,
                    subtitle: 'Name',
                    onTap: () => _editText('name', 'Your name'),
                  ),
                  if (email.isNotEmpty)
                    TgSettingsRow(icon: Icons.alternate_email, title: email, subtitle: 'Google account'),
                  if (phone.isNotEmpty) TgSettingsRow(icon: Icons.phone_outlined, title: phone, subtitle: 'Phone'),
                  TgSettingsRow(
                    icon: Icons.location_city_outlined,
                    title: city.isEmpty ? 'Add your city' : city,
                    subtitle: 'City',
                    onTap: () => _editText('city', 'City'),
                  ),
                  TgSettingsRow(
                    icon: Icons.add_a_photo_outlined,
                    title: 'Change profile photo',
                    onTap: _changePhoto,
                  ),
                  TgSettingsRow(
                    icon: Icons.auto_stories_outlined,
                    title: 'Add a 24h story',
                    subtitle: 'Share a study update with your groups',
                    showDivider: false,
                    onTap: () => postStoryFlow(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TgSection(
                header: 'Preparation',
                children: [
                  TgSettingsRow(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Aspirant profile',
                    subtitle: 'Subjects, goal and AI language for personalised help',
                    chevron: true,
                    onTap: () async {
                      await Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const AspirantProfileScreen()));
                      _load(refresh: true);
                    },
                  ),
                  TgSettingsRow(
                    icon: Icons.school_outlined,
                    title: 'Target exam',
                    value: exam.isEmpty ? 'Set' : exam,
                    onTap: () async {
                      final v = await pickExam(context, exam.isNotEmpty ? exam : 'Other');
                      if (v != null && v != exam) _update({'exam': v});
                    },
                  ),
                  TgSettingsRow(
                    icon: Icons.event_outlined,
                    title: 'Target year',
                    value: year == null ? 'Set' : '$year',
                    onTap: () async {
                      final years = List.generate(4, (i) => DateTime.now().year + i);
                      final current = year is int && years.contains(year) ? year : years[1];
                      final v = await showTgPicker<int>(context,
                          title: 'Target year', options: years, selected: current);
                      if (v != null && v != year) _update({'target_year': v});
                    },
                  ),
                  TgSettingsRow(
                    icon: Icons.tune,
                    title: 'Study preferences',
                    subtitle: [
                      _cap(me['level'] as String?),
                      _cap(me['study_time'] as String?),
                    ].where((s) => s.isNotEmpty).join(' · '),
                    chevron: true,
                    onTap: _openPreferences,
                  ),
                  TgSettingsRow(
                    icon: Icons.local_fire_department_outlined,
                    title: 'Study streak',
                    value: '$streak ${streak == 1 ? 'day' : 'days'}',
                    showDivider: false,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            ValueListenableBuilder<AiQuota?>(
              valueListenable: ApiService.aiQuota,
              builder: (ctx, q, _) => q?.isPro == true
                  ? const SizedBox.shrink()
                  : const ProUpsellCard(
                      title: 'RevisionDeck Pro · from ₹33/month',
                      body: 'Mock tests with reports, AI study plan, voice doubts, PDFs and more. Tap to see plans.',
                      margin: EdgeInsets.fromLTRB(12, 0, 12, 12),
                    ),
            ),
            TgSection(
              header: 'Study tools',
              children: [
                ValueListenableBuilder<AiQuota?>(
                  valueListenable: ApiService.aiQuota,
                  builder: (ctx, q, _) => TgSettingsRow(
                    icon: q?.isPro == true ? Icons.workspace_premium_outlined : Icons.auto_awesome_outlined,
                    title: q?.isPro == true ? '${q!.planName} · active' : 'Daily AI limits & Plan',
                    subtitle: q == null
                        ? 'View your daily AI limits'
                        : (q.isPro && q.proExpiresAt != null
                            ? 'Until ${formatDay(q.proExpiresAt!)} · ${q.breakdownSummary}'
                            : '${q.planName} · ${q.breakdownSummary}'),
                    chevron: true,
                    onTap: () => showAiQuotaSheet(ctx),
                  ),
                ),
                TgSettingsRow(
                  icon: Icons.school_outlined,
                  title: 'Exam prep',
                  subtitle: 'Mock tests, daily quiz, weak topics, study plan',
                  chevron: true,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrepHubScreen())),
                ),
                TgSettingsRow(
                  icon: Icons.event_repeat,
                  title: 'Scheduled AI decks',
                  subtitle: 'Daily or weekly decks with reminders',
                  chevron: true,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeckBuilderScreen())),
                ),
                TgSettingsRow(
                  icon: Icons.history,
                  title: 'Practice history',
                  subtitle: 'Scores, time and streak for every session',
                  chevron: true,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PracticeHistoryScreen())),
                ),
                TgSettingsRow(
                  icon: Icons.notifications_outlined,
                  title: 'Notifications',
                  chevron: true,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                ),
                TgSettingsRow(
                  icon: Icons.notifications_active_outlined,
                  title: 'Test notifications',
                  subtitle: 'Send a test message to this phone',
                  showDivider: false,
                  onTap: _testPush,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (me != null) ...[
              TgSection(
                header: 'Privacy',
                children: [
                  Builder(builder: (_) {
                    final isPublic = me['is_public'] == null
                        ? true
                        : (me['is_public'] == true || me['is_public'] == 1);
                    return TgSettingsRow(
                      icon: isPublic ? Icons.public_outlined : Icons.lock_outline,
                      title: 'Public profile',
                      subtitle: isPublic
                          ? 'Visible in study partner search'
                          : 'Private — hidden from public search',
                      trailing: Switch.adaptive(
                        value: isPublic,
                        activeTrackColor: kPrimary,
                        onChanged: (v) => _update({'is_public': v ? 1 : 0}),
                      ),
                      onTap: () => _update({'is_public': isPublic ? 0 : 1}),
                    );
                  }),
                  Builder(builder: (_) {
                    final show = me['show_last_seen'] == null || me['show_last_seen'] == true || me['show_last_seen'] == 1;
                    return TgSettingsRow(
                      icon: show ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      title: 'Last seen & online',
                      subtitle: show
                          ? 'Partners can see when you were last online'
                          : "Hidden — you also won't see others' last seen",
                      showDivider: false,
                      trailing: Switch.adaptive(
                        value: show,
                        activeTrackColor: kPrimary,
                        onChanged: (v) => _update({'show_last_seen': v ? 1 : 0}),
                      ),
                      onTap: () => _update({'show_last_seen': show ? 0 : 1}),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TgSection(
              header: 'Appearance',
              children: [
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: ThemeController.mode,
                  builder: (_, current, __) => TgSettingsRow(
                    icon: current == ThemeMode.dark ? Icons.dark_mode_outlined : Icons.brightness_6_outlined,
                    title: 'Theme',
                    value: ThemeController.labelFor(current),
                    onTap: () async {
                      final picked = await showTgPicker<ThemeMode>(
                        context,
                        title: 'Theme',
                        options: const [ThemeMode.light, ThemeMode.dark, ThemeMode.system],
                        selected: current,
                        labelOf: ThemeController.labelFor,
                      );
                      if (picked != null && picked != current) {
                        await ThemeController.setMode(picked);
                      }
                    },
                  ),
                ),
                ValueListenableBuilder<UiDensity>(
                  valueListenable: ThemeController.density,
                  builder: (_, current, __) => TgSettingsRow(
                    icon: current == UiDensity.comfortable ? Icons.view_agenda_outlined : Icons.density_small,
                    title: 'Layout',
                    subtitle: 'Fit more on screen',
                    value: ThemeController.densityLabel(current),
                    onTap: () async {
                      final picked = await showTgPicker<UiDensity>(
                        context,
                        title: 'Layout',
                        options: UiDensity.values,
                        selected: current,
                        labelOf: ThemeController.densityLabel,
                      );
                      if (picked != null && picked != current) {
                        await ThemeController.setDensity(picked);
                      }
                    },
                  ),
                ),
                ValueListenableBuilder<String>(
                  valueListenable: ChatWallpaperController.selected,
                  builder: (_, id, __) => TgSettingsRow(
                    icon: Icons.wallpaper_outlined,
                    title: 'Chat wallpaper',
                    value: id == ChatWallpaper.photoId ? 'My photo' : ChatWallpaper.byId(id).label,
                    showDivider: false,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ChatWallpaperScreen()),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TgSection(
              header: 'Help & legal',
              children: [
                TgSettingsRow(
                  icon: Icons.help_outline,
                  title: 'Help & FAQ',
                  chevron: true,
                  onTap: () => openWebsitePage(context, '/faq'),
                ),
                TgSettingsRow(
                  icon: Icons.support_agent_outlined,
                  title: 'Contact support',
                  subtitle: 'Account, payments, bugs or feedback',
                  chevron: true,
                  onTap: () => openWebsitePage(context, '/contact'),
                ),
                TgSettingsRow(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy policy',
                  chevron: true,
                  onTap: () => openWebsitePage(context, '/privacy'),
                ),
                TgSettingsRow(
                  icon: Icons.description_outlined,
                  title: 'Terms of service',
                  chevron: true,
                  onTap: () => openWebsitePage(context, '/terms'),
                ),
                TgSettingsRow(
                  icon: Icons.info_outline,
                  title: 'About RevisionDeck',
                  showDivider: false,
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'RevisionDeck',
                    applicationVersion: _kAppVersion,
                    applicationIcon: const TgBrandLogo(size: 48),
                    applicationLegalese: 'Flashcards, study groups and an AI tutor for Indian exam aspirants.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TgSection(
              children: [
                TgSettingsRow(icon: Icons.logout, title: 'Log out', danger: true, onTap: _logout),
                TgSettingsRow(
                  icon: Icons.person_remove_outlined,
                  title: 'Delete account',
                  subtitle: 'Permanently remove your account and data',
                  danger: true,
                  showDivider: false,
                  onTap: _requestDeletion,
                ),
              ],
            ),
            if (ApiService.testMode) const TgFootnote('You are signed in with the shared test account.'),
            Padding(
              padding: EdgeInsets.fromLTRB(0, 20, 0, 20 + MediaQuery.paddingOf(context).bottom),
              child: Text('RevisionDeck for Android v$_kAppVersion',
                  textAlign: TextAlign.center, style: tgStyle(13, color: context.tg.sub)),
            ),
          ],
        ),
      ),
    );
  }
}
