import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../services/api_service.dart';
import 'chat_widgets.dart' show UpgradeProButton, formatDay;
import 'tg_widgets.dart';

const kProGold = Color(0xFFF59E0B);
const kProGradient = [Color(0xFFFBBF24), Color(0xFFF59E0B)];

/// True when the signed-in user currently has Pro (from the last quota/me response).
bool get isProUser => ApiService.aiQuota.value?.isPro ?? false;

/// Small "PRO" pill shown next to Pro members' names.
class ProBadge extends StatelessWidget {
  final double size;
  const ProBadge({super.key, this.size = 10.5});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.5, vertical: size * 0.12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: kProGradient),
        borderRadius: BorderRadius.circular(size),
      ),
      child: Text('PRO',
          style: tgStyle(size, w: FontWeight.w800, color: Colors.white, letterSpacing: 0.6, height: 1.25)),
    );
  }
}

/// Small lock + PRO tag for buttons/menu rows that need Pro.
class ProLockTag extends StatelessWidget {
  const ProLockTag({super.key});

  @override
  Widget build(BuildContext context) {
    if (isProUser) return const SizedBox.shrink();
    return const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.lock_outline_rounded, size: 13, color: kProGold),
      SizedBox(width: 3),
      ProBadge(size: 9.5),
    ]);
  }
}

class ProPerk {
  final IconData icon;
  final String title;
  final String free;
  final String pro;
  const ProPerk(this.icon, this.title, this.free, this.pro);
}

const kProPerks = <ProPerk>[
  ProPerk(Icons.timer_outlined, 'Timed mock tests', '1 short test a week', '30–100 questions, 5 a day + full report'),
  ProPerk(Icons.insights_outlined, 'Weak-topic report', 'Your weakest topic', 'Every topic + accuracy trends'),
  ProPerk(Icons.event_note_outlined, 'AI study plan', '—', 'Weekly plan that adapts to you'),
  ProPerk(Icons.document_scanner_outlined, 'Notes & PDF → flashcards', '1 photo a day', '10 a day, 8 pages each + PDFs'),
  ProPerk(Icons.photo_camera_outlined, 'Photo doubts', '2 a day', '15 a day'),
  ProPerk(Icons.mic_none_rounded, 'Voice doubts (Hindi/English)', '—', 'Ask by speaking'),
  ProPerk(Icons.newspaper_outlined, 'Daily current-affairs quiz', '3 questions', 'All 10 + explanations'),
  ProPerk(Icons.forum_outlined, 'AI Tutor · decks · quizzes', '10 · 5 · 5 a day', '50 · 30 · 30 a day'),
  ProPerk(Icons.groups_outlined, 'Study groups', 'Up to 15 members', 'Up to 50 + quiz battles'),
  ProPerk(Icons.picture_as_pdf_outlined, 'Export decks to PDF', '—', 'Print or share any deck'),
  ProPerk(Icons.rocket_launch_outlined, 'Boost Threads posts', '—', '3 boosts a month (24h on top)'),
  ProPerk(Icons.verified_outlined, 'PRO badge + priority matching', '—', 'Shown higher to study partners'),
];

/// Compact list of what Pro adds; used in the quota sheet and Settings.
class ProPerksCard extends StatelessWidget {
  final bool isPro;
  final int max;
  const ProPerksCard({super.key, required this.isPro, this.max = 12});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(isPro ? 'Your Pro benefits' : 'What Pro unlocks',
                style: tgStyle(13.5, w: FontWeight.w700, color: c.text)),
            const SizedBox(width: 6),
            const ProBadge(size: 9.5),
          ]),
          const SizedBox(height: 8),
          for (final p in kProPerks.take(max))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(p.icon, size: 17, color: kPrimary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${p.title}  ', style: tgStyle(13, w: FontWeight.w600, color: c.text)),
                    TextSpan(text: p.pro, style: tgStyle(12.5, color: c.sub)),
                  ])),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

/// True when the backend refused because the feature needs Pro (HTTP 402).
bool isProRequiredError(Object e) => e is DioException && e.response?.statusCode == 402;

/// Shows the Pro sheet for a 402 error and returns true; otherwise false so the caller handles the error.
Future<bool> handleProError(BuildContext context, Object e) async {
  if (!isProRequiredError(e)) return false;
  await showProSheet(context, reason: apiErrorMessage(e));
  return true;
}

/// Plan picker (Monthly ₹50 / Yearly ₹399) with the full perk list. Returns true if the user upgraded.
Future<bool> showProSheet(BuildContext context, {String? reason}) async {
  final upgraded = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ProSheet(reason: reason),
  );
  if (upgraded == true && context.mounted) {
    showTgSnack(context, 'Welcome to RevisionDeck Pro! 🎉');
  }
  return upgraded == true;
}

class _ProSheet extends StatefulWidget {
  final String? reason;
  const _ProSheet({this.reason});

  @override
  State<_ProSheet> createState() => _ProSheetState();
}

class _ProSheetState extends State<_ProSheet> {
  String _plan = 'yearly';

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final q = ApiService.aiQuota.value;
    final isPro = q?.isPro ?? false;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Center(child: TgSheetHandle()),
                const SizedBox(height: 8),
                Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: kProGradient),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('RevisionDeck Pro', style: tgStyle(19, w: FontWeight.w800, color: c.text)),
                      Text(
                        isPro
                            ? '${q?.planName ?? 'Pro'}${q?.proExpiresAt != null ? ' · active until ${formatDay(q!.proExpiresAt!)}' : ''}'
                            : 'Study smarter. Basics stay free forever.',
                        style: tgStyle(13, color: c.sub),
                      ),
                    ]),
                  ),
                ]),
                if (widget.reason != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: kProGold.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      const Icon(Icons.lock_outline_rounded, size: 18, color: kProGold),
                      const SizedBox(width: 8),
                      Expanded(child: Text(widget.reason!, style: tgStyle(13, color: c.text, height: 1.35))),
                    ]),
                  ),
                ],
                const SizedBox(height: 14),
                _PlanTile(
                  selected: _plan == 'yearly',
                  title: 'Yearly',
                  price: '₹399',
                  per: '/year',
                  note: 'Just ₹33/month · save 33%',
                  tag: 'BEST VALUE',
                  onTap: () => setState(() => _plan = 'yearly'),
                ),
                const SizedBox(height: 10),
                _PlanTile(
                  selected: _plan == 'monthly',
                  title: 'Monthly',
                  price: '₹50',
                  per: '/month',
                  note: 'Pay as you go · 30 days',
                  onTap: () => setState(() => _plan = 'monthly'),
                ),
                const SizedBox(height: 14),
                UpgradeProButton(
                  key: ValueKey(_plan),
                  plan: _plan,
                  label: isPro
                      ? (_plan == 'yearly' ? 'Add a year · ₹399' : 'Already Pro')
                      : null,
                  onUpgraded: () => Navigator.pop(context, true),
                ),
                const SizedBox(height: 6),
                Text('One-time payment via Razorpay (UPI, cards, wallets). No auto-renewal.',
                    textAlign: TextAlign.center, style: tgStyle(11.5, color: c.hint)),
                const SizedBox(height: 16),
                Text('FREE vs PRO', style: tgStyle(12, w: FontWeight.w700, color: c.sub, letterSpacing: 0.6)),
                const SizedBox(height: 8),
                for (final p in kProPerks) _PerkRow(p),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  final bool selected;
  final String title, price, per, note;
  final String? tag;
  final VoidCallback onTap;
  const _PlanTile({
    required this.selected,
    required this.title,
    required this.price,
    required this.per,
    required this.note,
    this.tag,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? kPrimary.withValues(alpha: 0.07) : c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? kPrimary : c.divider, width: selected ? 2 : 1),
        ),
        child: Row(children: [
          Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? kPrimary : c.hint, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(title, style: tgStyle(15.5, w: FontWeight.w700, color: c.text)),
                if (tag != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: kSuccess, borderRadius: BorderRadius.circular(6)),
                    child: Text(tag!, style: tgStyle(9.5, w: FontWeight.w800, color: Colors.white, letterSpacing: 0.4)),
                  ),
                ],
              ]),
              const SizedBox(height: 2),
              Text(note, style: tgStyle(12.5, color: c.sub)),
            ]),
          ),
          Text.rich(TextSpan(children: [
            TextSpan(text: price, style: tgStyle(20, w: FontWeight.w800, color: c.text)),
            TextSpan(text: per, style: tgStyle(12, color: c.sub)),
          ])),
        ]),
      ),
    );
  }
}

class _PerkRow extends StatelessWidget {
  final ProPerk p;
  const _PerkRow(this.p);

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: kPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(9)),
          child: Icon(p.icon, size: 17, color: kPrimary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.title, style: tgStyle(13.5, w: FontWeight.w600, color: c.text)),
            const SizedBox(height: 1),
            Text.rich(TextSpan(children: [
              TextSpan(text: 'Free: ${p.free}   ', style: tgStyle(12, color: c.hint)),
              TextSpan(text: 'Pro: ${p.pro}', style: tgStyle(12, w: FontWeight.w600, color: kSuccess)),
            ])),
          ]),
        ),
      ]),
    );
  }
}

/// Inline card that sells a locked feature; tapping opens the Pro sheet.
class ProUpsellCard extends StatelessWidget {
  final String title;
  final String body;
  final EdgeInsetsGeometry margin;
  const ProUpsellCard({super.key, required this.title, required this.body, this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [kProGold.withValues(alpha: 0.14), kPrimary.withValues(alpha: 0.08)]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kProGold.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showProSheet(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const Icon(Icons.lock_open_rounded, color: kProGold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: tgStyle(14.5, w: FontWeight.w700, color: c.text)),
                const SizedBox(height: 2),
                Text(body, style: tgStyle(12.5, color: c.sub, height: 1.35)),
              ]),
            ),
            const SizedBox(width: 8),
            const ProBadge(),
          ]),
        ),
      ),
    );
  }
}
