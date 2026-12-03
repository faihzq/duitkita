import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:duitkita/config/design_tokens.dart';
import 'package:duitkita/models/group_model.dart';
import 'package:duitkita/models/trip_model.dart';
import 'package:duitkita/services/group_service.dart';
import 'package:duitkita/services/profile_service.dart';
import 'package:duitkita/services/trip_service.dart';
import 'package:duitkita/utils/utils.dart';

/// Groups and trips the user has been invited to, each with Accept and
/// Decline. Nobody joins a group or trip without saying yes here.
/// Shows nothing when there are no invites.
class PendingInvitesCard extends ConsumerWidget {
  final String userId;

  /// Around the card, and only when it shows — so no invites leaves no gap.
  final EdgeInsetsGeometry padding;

  const PendingInvitesCard({
    super.key,
    required this.userId,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups =
        ref.watch(groupInvitesStreamProvider(userId)).valueOrNull ?? const [];
    final trips =
        ref.watch(tripInvitesStreamProvider(userId)).valueOrNull ?? const [];
    if (groups.isEmpty && trips.isEmpty) return const SizedBox.shrink();

    return Padding(padding: padding, child: _card(context, ref, groups, trips));
  }

  Widget _card(
    BuildContext context,
    WidgetRef ref,
    List<GroupModel> groups,
    List<TripModel> trips,
  ) {
    return Container(
      padding: const EdgeInsets.all(DS.cardPad),
      decoration: BoxDecoration(
        color: DT.surface,
        borderRadius: BorderRadius.circular(DS.cardRadius),
        border: Border.all(color: DT.accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            groups.length + trips.length == 1
                ? 'You have an invitation'
                : 'You have ${groups.length + trips.length} invitations',
            style: GoogleFonts.manrope(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: DT.text,
            ),
          ),
          for (final g in groups)
            _InviteRow(
              key: ValueKey('group-${g.id}'),
              icon: Icons.groups_rounded,
              title: g.name,
              invitedBy: g.invites[userId]?.invitedByName,
              kind: 'group',
              onAccept: () => _acceptGroup(context, ref, g),
              onDecline:
                  () => _decline(
                    context,
                    () => ref
                        .read(groupServiceProvider)
                        .removeInvite(groupId: g.id, userId: userId),
                  ),
            ),
          for (final t in trips)
            _InviteRow(
              key: ValueKey('trip-${t.id}'),
              icon: Icons.luggage_rounded,
              title: t.name,
              invitedBy: t.invites[userId]?.invitedByName,
              kind: 'trip',
              onAccept: () => _acceptTrip(context, ref, t),
              onDecline:
                  () => _decline(
                    context,
                    () => ref
                        .read(tripServiceProvider)
                        .removeInvite(tripId: t.id, userId: userId),
                  ),
            ),
        ],
      ),
    );
  }

  Future<void> _acceptGroup(
    BuildContext context,
    WidgetRef ref,
    GroupModel group,
  ) async {
    final me = await ref.read(profileServiceProvider).getUserProfile(userId);
    try {
      await ref
          .read(groupServiceProvider)
          .acceptInvite(
            groupId: group.id,
            userId: userId,
            userName: me?.name ?? group.invites[userId]?.name ?? 'Member',
            userEmail: me?.email,
          );
      if (context.mounted) showSnackBar(context, 'You joined ${group.name}');
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, 'Could not join: $e', isError: true);
      }
    }
  }

  Future<void> _acceptTrip(
    BuildContext context,
    WidgetRef ref,
    TripModel trip,
  ) async {
    final me = await ref.read(profileServiceProvider).getUserProfile(userId);
    try {
      await ref
          .read(tripServiceProvider)
          .acceptInvite(
            tripId: trip.id,
            me: TripTraveller(
              userId: userId,
              name: me?.name ?? trip.invites[userId]?.name ?? 'Traveller',
              photoUrl: me?.profileImageUrl,
            ),
          );
      if (context.mounted) showSnackBar(context, 'You joined ${trip.name}');
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, 'Could not join: $e', isError: true);
      }
    }
  }

  Future<void> _decline(
    BuildContext context,
    Future<void> Function() remove,
  ) async {
    try {
      await remove();
      if (context.mounted) showSnackBar(context, 'Invitation declined');
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, 'Could not decline: $e', isError: true);
      }
    }
  }
}

class _InviteRow extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? invitedBy;
  final String kind;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;

  const _InviteRow({
    super.key,
    required this.icon,
    required this.title,
    required this.invitedBy,
    required this.kind,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  State<_InviteRow> createState() => _InviteRowState();
}

class _InviteRowState extends State<_InviteRow> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: DS.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: DT.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(widget.icon, size: 20, color: DT.accentDeep),
              ),
              const SizedBox(width: DS.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: GoogleFonts.manrope(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: DT.text,
                      ),
                    ),
                    Text(
                      widget.invitedBy == null
                          ? 'You are invited to this ${widget.kind}'
                          : '${widget.invitedBy} invited you to this ${widget.kind}',
                      style: GoogleFonts.manrope(
                        fontSize: 13,
                        color: DT.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: DS.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _run(widget.onDecline),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DT.textSecondary,
                    minimumSize: const Size.fromHeight(48),
                    side: const BorderSide(color: DT.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Decline',
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: DS.sm),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _run(widget.onAccept),
                  style: FilledButton.styleFrom(
                    backgroundColor: DT.text,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Accept',
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
