import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:duitkita/config/design_tokens.dart';
import 'package:duitkita/controllers/auth_controller.dart';
import 'package:duitkita/models/debt_model.dart';
import 'package:duitkita/models/group_model.dart';
import 'package:duitkita/services/debt_service.dart';
import 'package:duitkita/services/group_service.dart';
import 'package:duitkita/widgets/group_icon_avatar.dart';

/// What the "+" sheet decided to open. The sheet only chooses; the caller
/// opens the real screen, so a payment made from here goes through exactly
/// the same flow as one made from the group or debt page.
sealed class AddEntryChoice {
  const AddEntryChoice();
}

/// Pay into [group] — opens the main group payment screen.
class PayGroupChoice extends AddEntryChoice {
  final GroupModel group;
  const PayGroupChoice(this.group);
}

/// Add a recurring bill — opens the add form already set to Bill.
class AddBillChoice extends AddEntryChoice {
  const AddBillChoice();
}

/// Record a payment on [debt] — opens the debt's "record payment" sheet.
class PayDebtChoice extends AddEntryChoice {
  final DebtModel debt;
  const PayDebtChoice(this.debt);
}

enum _EntryType { group, bill, loan }

class AddEntrySheet extends ConsumerStatefulWidget {
  const AddEntrySheet({super.key});

  @override
  ConsumerState<AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends ConsumerState<AddEntrySheet> {
  int _step = 1;
  _EntryType _type = _EntryType.group;

  String get _stepTitle => switch ((_step, _type)) {
    (1, _) => 'New entry',
    (_, _EntryType.loan) => 'Which loan?',
    _ => 'Which group?',
  };

  void _continue() {
    if (_type == _EntryType.bill) {
      Navigator.of(context).pop(const AddBillChoice());
    } else {
      setState(() => _step = 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authControllerProvider.notifier).currentUser?.uid;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: DT.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Drag handle ───────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: DT.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),

          // ── Header ────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _stepTitle,
                    style: GoogleFonts.manrope(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: DT.text,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: DT.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: DT.border),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: DT.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Step progress ─────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: List.generate(2, (i) {
                return Expanded(
                  child: Container(
                    height: 4,
                    margin: EdgeInsets.only(right: i == 0 ? 6 : 0),
                    decoration: BoxDecoration(
                      color: i < _step ? DT.accent : DT.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ),

          // ── Step body ─────────────────────────────────────────
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: switch ((_step, _type)) {
                (1, _) => _TypeStep(
                  selected: _type,
                  onSelect: (t) => setState(() => _type = t),
                ),
                (_, _EntryType.loan) => _DebtPicker(userId: userId),
                _ => _GroupPicker(userId: userId),
              },
            ),
          ),

          // ── Footer ────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: const BoxDecoration(
              color: DT.surface,
              border: Border(top: BorderSide(color: DT.border)),
            ),
            child: SafeArea(
              top: false,
              child:
                  _step == 1
                      ? _FooterButton(
                        onTap: _continue,
                        filled: true,
                        label: 'Continue',
                        icon: Icons.arrow_forward_rounded,
                      )
                      : _FooterButton(
                        onTap: () => setState(() => _step = 1),
                        filled: false,
                        label: 'Back',
                        icon: Icons.chevron_left_rounded,
                        iconFirst: true,
                      ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool filled;
  final String label;
  final IconData icon;
  final bool iconFirst;
  const _FooterButton({
    required this.onTap,
    required this.filled,
    required this.label,
    required this.icon,
    this.iconFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = filled ? Colors.white : DT.text;
    final iconWidget = Icon(icon, size: 16, color: color);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: filled ? DT.text : DT.surface,
          borderRadius: BorderRadius.circular(12),
          border: filled ? null : Border.all(color: DT.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (iconFirst) ...[iconWidget, const SizedBox(width: 6)],
            Text(
              label,
              style: GoogleFonts.manrope(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            if (!iconFirst) ...[const SizedBox(width: 6), iconWidget],
          ],
        ),
      ),
    );
  }
}

// ─── Step 1 — Type ────────────────────────────────────────────────────────────

class _TypeStep extends StatelessWidget {
  final _EntryType selected;
  final void Function(_EntryType) onSelect;
  const _TypeStep({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final types = [
      (
        type: _EntryType.group,
        icon: Icons.receipt_outlined,
        label: 'Group payment',
        sub: 'Monthly contribution',
        fg: DT.catGroups,
      ),
      (
        type: _EntryType.bill,
        icon: Icons.receipt_long_outlined,
        label: 'Bill / subscription',
        sub: 'Recurring payment',
        fg: DT.catBills,
      ),
      (
        type: _EntryType.loan,
        icon: Icons.account_balance_outlined,
        label: 'Loan payment',
        sub: 'Pay down a debt',
        fg: DT.catDebts,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label(text: 'WHAT KIND OF ENTRY?'),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.4,
          children:
              types.map((t) {
                final active = selected == t.type;
                return GestureDetector(
                  onTap: () => onSelect(t.type),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: active ? DT.accentSoft : DT.surface,
                      borderRadius: BorderRadius.circular(DS.cardRadius),
                      border: Border.all(
                        color: active ? DT.accent : DT.border,
                        width: active ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          t.icon,
                          size: 22,
                          color: active ? DT.accentDeep : t.fg,
                        ),
                        const Spacer(),
                        Text(
                          t.label,
                          style: GoogleFonts.manrope(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: DT.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.sub,
                          style: GoogleFonts.manrope(
                            fontSize: 11,
                            color: DT.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
        ),
      ],
    );
  }
}

// ─── Step 2 — Pick a group or a loan ──────────────────────────────────────────

class _GroupPicker extends ConsumerWidget {
  final String? userId;
  const _GroupPicker({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = userId;
    if (uid == null) return const SizedBox.shrink();
    return ref
        .watch(userGroupsStreamProvider(uid))
        .when(
          loading: () => const _Loading(),
          error: (_, _) => const _Empty(text: 'Could not load your groups'),
          data: (groups) {
            // A settled group takes no more contributions; its page hides Pay.
            final open = groups.where((g) => !g.isSettled).toList();
            if (open.isEmpty) {
              return const _Empty(text: 'No groups to pay into yet');
            }
            return Column(
              children: [
                for (final g in open)
                  _PickTile(
                    onTap: () => Navigator.of(context).pop(PayGroupChoice(g)),
                    leading: GroupIconAvatar(
                      iconEmoji: g.iconEmoji,
                      iconUrl: g.iconUrl,
                      size: 36,
                      radius: 10,
                      background: DT.catGroupsSoft,
                      fallback: Text(
                        _initials(g.name),
                        style: GoogleFonts.manrope(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: DT.catGroups,
                        ),
                      ),
                    ),
                    title: g.name,
                    subtitle:
                        g.monthlyAmount > 0
                            ? 'RM${g.monthlyAmount.toStringAsFixed(2)}/month · ${g.memberCount} member${g.memberCount == 1 ? '' : 's'}'
                            : '${g.memberCount} member${g.memberCount == 1 ? '' : 's'}',
                  ),
              ],
            );
          },
        );
  }

  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) return '?';
    if (words.length == 1) {
      return words.first
          .substring(0, words.first.length.clamp(0, 2))
          .toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }
}

class _DebtPicker extends ConsumerWidget {
  final String? userId;
  const _DebtPicker({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = userId;
    if (uid == null) return const SizedBox.shrink();
    return ref
        .watch(userDebtsStreamProvider(uid))
        .when(
          loading: () => const _Loading(),
          error: (_, _) => const _Empty(text: 'Could not load your loans'),
          data: (all) {
            final debts = all.where((d) => d.isDebt).toList();
            if (debts.isEmpty) {
              return const _Empty(
                text: 'No active loans — add one from the Debts tab',
              );
            }
            return Column(
              children: [
                for (final d in debts)
                  _PickTile(
                    onTap: () => Navigator.of(context).pop(PayDebtChoice(d)),
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: DT.catDebtsSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        d.categoryInfo.icon,
                        size: 18,
                        color: DT.catDebts,
                      ),
                    ),
                    title: d.title,
                    subtitle:
                        'RM${d.monthlyPayment.toStringAsFixed(2)}/month · '
                        'RM${d.remainingBalance.toStringAsFixed(2)} left',
                  ),
              ],
            );
          },
        );
  }
}

class _PickTile extends StatelessWidget {
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String subtitle;
  const _PickTile({
    required this.onTap,
    required this.leading,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: DT.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: DT.border),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.manrope(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: DT.text,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.manrope(
                      fontSize: 11,
                      color: DT.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: DT.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(20),
    child: Center(
      child: SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: DT.accent),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty({required this.text});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: DT.surface,
      borderRadius: BorderRadius.circular(DS.cardRadius),
      border: Border.all(color: DT.border),
    ),
    child: Text(
      text,
      style: GoogleFonts.manrope(fontSize: 13, color: DT.textTertiary),
    ),
  );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label({required this.text});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: GoogleFonts.manrope(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: DT.textSecondary,
      letterSpacing: 0.8,
    ),
  );
}
