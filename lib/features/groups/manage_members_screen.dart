import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:duitkita/config/design_tokens.dart';
import 'package:duitkita/config/app_links.dart';
import 'package:duitkita/controllers/auth_controller.dart';
import 'package:duitkita/models/pending_invite.dart';
import 'package:duitkita/services/group_service.dart';
import 'package:duitkita/services/profile_service.dart';
import 'package:duitkita/utils/utils.dart';
import 'package:duitkita/utils/username.dart';

class ManageMembersScreen extends ConsumerStatefulWidget {
  final String groupId;
  final String groupName;

  const ManageMembersScreen({
    super.key,
    required this.groupId,
    required this.groupName,
  });

  @override
  ConsumerState<ManageMembersScreen> createState() =>
      _ManageMembersScreenState();
}

class _ManageMembersScreenState extends ConsumerState<ManageMembersScreen> {
  final _emailCtrl = TextEditingController();
  bool _isLoading = false;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkAdmin() async {
    final uid = ref.read(authControllerProvider.notifier).currentUser?.uid;
    if (uid == null) return;
    final ok = await ref
        .read(groupServiceProvider)
        .isUserAdmin(widget.groupId, uid);
    if (mounted) setState(() => _isAdmin = ok);
  }

  Future<void> _addMember() async {
    final input = _emailCtrl.text.trim();
    // Either identifier works: a handle resolves in one read, an email keeps
    // working for accounts that predate usernames.
    final looksLikeEmail = input.contains('@') && input.contains('.');
    if (input.isEmpty ||
        (looksLikeEmail ? !isValidEmail(input) : !isValidUsername(input))) {
      _snack('Enter a username or email address', isError: true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final profileService = ref.read(profileServiceProvider);
      final userId = await profileService.findUserId(input);
      if (userId == null) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        _showInviteDialog(input, isEmail: looksLikeEmail);
        return;
      }
      final profile = await profileService.getUserProfile(userId);
      final me = ref.read(authControllerProvider.notifier).currentUser;
      final myProfile =
          me == null ? null : await profileService.getUserProfile(me.uid);
      // An invite, not a membership: they join once they accept.
      await ref
          .read(groupServiceProvider)
          .inviteMember(
            groupId: widget.groupId,
            invite: PendingInvite(
              userId: userId,
              name: profile?.name ?? input,
              photoUrl: profile?.profileImageUrl,
              // Only an address that was actually typed — never a handle.
              email: looksLikeEmail ? input : null,
              invitedBy: me?.uid ?? '',
              invitedByName: myProfile?.name ?? 'A group admin',
              invitedAt: DateTime.now(),
            ),
          );
      if (mounted) {
        _snack('Invite sent — they join once they accept');
        _emailCtrl.clear();
      }
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceAll('Exception: ', ''), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _cancelInvite(PendingInvite invite) async {
    try {
      await ref
          .read(groupServiceProvider)
          .removeInvite(groupId: widget.groupId, userId: invite.userId);
      if (mounted) _snack('Invite to ${invite.name} cancelled');
    } catch (e) {
      if (mounted) _snack('Could not cancel the invite: $e', isError: true);
    }
  }

  void _showInviteDialog(String identifier, {required bool isEmail}) {
    final label = isEmail ? identifier : '@${normaliseUsername(identifier)}';
    showDialog(
      context: context,
      builder:
          (ctx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: DT.surface,
            child: Padding(
              padding: const EdgeInsets.all(DS.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: DT.warningSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_off_outlined,
                          color: DT.warning,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'User Not Found',
                          style: GoogleFonts.manrope(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: DT.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text.rich(
                    TextSpan(
                      style: GoogleFonts.manrope(
                        fontSize: 13,
                        color: DT.textSecondary,
                        height: 1.5,
                      ),
                      children: [
                        const TextSpan(text: 'No account found for '),
                        TextSpan(
                          text: label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: DT.text,
                          ),
                        ),
                        const TextSpan(
                          text:
                              '.\n\nWould you like to send them an invitation?',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: DS.xl),
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      _sendInvite(label, isEmail: isEmail);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: DT.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          'Send Invite',
                          style: GoogleFonts.manrope(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Center(
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.manrope(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: DT.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Future<void> _sendInvite(String identifier, {required bool isEmail}) async {
    final closing =
        isEmail
            ? 'Sign up with $identifier and let me know so I can add you!'
            : 'Sign up and grab the username $identifier, then let me know so I can add you!';
    final msg =
        'Hey! I\'m inviting you to join "${widget.groupName}" on DuitKita - '
        'our family app for tracking monthly payments and expenses.\n\n'
        'Download: $kAppDownloadUrl\n\n'
        '$closing';
    await SharePlus.instance.share(
      ShareParams(text: msg, subject: 'Join ${widget.groupName} on DuitKita'),
    );
  }

  void _shareInvite() {
    final msg =
        'Join "${widget.groupName}" on DuitKita! Track monthly payments with family.\n\n'
        'Download: $kAppDownloadUrl';
    SharePlus.instance.share(
      ShareParams(text: msg, subject: 'Join ${widget.groupName} on DuitKita'),
    );
  }

  Future<void> _removeMember(String userId, String userName) async {
    final currentUid =
        ref.read(authControllerProvider.notifier).currentUser?.uid;
    if (userId == currentUid) {
      _snack('You cannot remove yourself', isError: true);
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: DT.surface,
            child: Padding(
              padding: const EdgeInsets.all(DS.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: DT.dangerSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_remove_outlined,
                          color: DT.danger,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Remove Member',
                          style: GoogleFonts.manrope(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: DT.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Remove $userName from this group?',
                    style: GoogleFonts.manrope(
                      fontSize: 13,
                      color: DT.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: DS.xl),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx, true),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: DT.danger,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          'Remove',
                          style: GoogleFonts.manrope(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx, false),
                    child: Center(
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.manrope(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: DT.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );

    if (ok != true) return;
    try {
      await ref
          .read(groupServiceProvider)
          .removeMemberFromGroup(groupId: widget.groupId, userId: userId);
      if (mounted) _snack('Member removed');
    } catch (e) {
      if (mounted) _snack('Failed: $e', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    showSnackBar(context, msg, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    final currentUid =
        ref.watch(authControllerProvider.notifier).currentUser?.uid;
    final membersAsync = ref.watch(groupMembersStreamProvider(widget.groupId));

    return Scaffold(
      backgroundColor: DT.bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(DS.lg, 10, DS.lg, 0),
              child: Row(
                children: [
                  _IconBtn(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Members',
                      style: GoogleFonts.manrope(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: DT.text,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  if (_isAdmin)
                    _IconBtn(
                      icon: Icons.person_add_outlined,
                      onTap: _shareInvite,
                    ),
                ],
              ),
            ),

            // ── Add member input (admin only) ────────────────────────
            if (_isAdmin)
              Padding(
                padding: const EdgeInsets.fromLTRB(DS.lg, DS.md, DS.lg, 0),
                child: Container(
                  padding: const EdgeInsets.all(DS.md),
                  decoration: BoxDecoration(
                    color: DT.surface,
                    border: Border.all(color: DT.border),
                    borderRadius: BorderRadius.circular(DS.cardRadius),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Invite by username or email',
                        style: GoogleFonts.manrope(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: DT.text,
                        ),
                      ),
                      const SizedBox(height: DS.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.text,
                              autocorrect: false,
                              textCapitalization: TextCapitalization.none,
                              style: GoogleFonts.manrope(
                                fontSize: 14,
                                color: DT.text,
                              ),
                              decoration: InputDecoration(
                                hintText: '@username or member@email.com',
                                hintStyle: GoogleFonts.manrope(
                                  fontSize: 14,
                                  color: DT.textTertiary,
                                ),
                                prefixIcon: const Icon(
                                  Icons.alternate_email_rounded,
                                  size: 18,
                                  color: DT.textSecondary,
                                ),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                filled: true,
                                fillColor: DT.bg,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(color: DT.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(color: DT.border),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: DT.accent,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              onSubmitted:
                                  (_) => _isLoading ? null : _addMember(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _isLoading ? null : _addMember,
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: DT.accent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child:
                                  _isLoading
                                      ? const Center(
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                      : const Icon(
                                        Icons.person_add_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // ── Pending invites (admin only) ─────────────────────────
            if (_isAdmin)
              _PendingInvites(
                invites:
                    ref
                        .watch(groupStreamProvider(widget.groupId))
                        .valueOrNull
                        ?.invites
                        .values
                        .toList() ??
                    const [],
                onCancel: _cancelInvite,
              ),

            // ── Members list ─────────────────────────────────────────
            Expanded(
              child: membersAsync.when(
                loading:
                    () => const Center(
                      child: CircularProgressIndicator(
                        color: DT.accent,
                        strokeWidth: 2,
                      ),
                    ),
                error:
                    (e, _) => Center(
                      child: Text(
                        'Error: $e',
                        style: GoogleFonts.manrope(color: DT.textSecondary),
                      ),
                    ),
                data: (members) {
                  if (members.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(DS.xl),
                            decoration: BoxDecoration(
                              color: DT.primarySoft,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.people_outline,
                              size: 40,
                              color: DT.textSecondary,
                            ),
                          ),
                          const SizedBox(height: DS.lg),
                          Text(
                            'No members yet',
                            style: GoogleFonts.manrope(
                              fontSize: 15,
                              color: DT.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      DS.lg,
                      DS.md,
                      DS.lg,
                      DS.xxxl,
                    ),
                    itemCount: members.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final m = members[i];
                      final isMe = m.userId == currentUid;
                      return Container(
                        padding: const EdgeInsets.all(DS.md),
                        decoration: BoxDecoration(
                          color: DT.surface,
                          border: Border.all(color: DT.border),
                          borderRadius: BorderRadius.circular(DS.cardRadius),
                        ),
                        child: Row(
                          children: [
                            // Avatar
                            _MemberAvatar(
                              userId: m.userId,
                              name: m.userName,
                              isAdmin: m.isAdmin,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          m.userName,
                                          style: GoogleFonts.manrope(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: DT.text,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (m.isAdmin) ...[
                                        const SizedBox(width: 6),
                                        _Chip(
                                          label: 'Admin',
                                          bg: DT.primarySoft,
                                          fg: DT.primary,
                                        ),
                                      ],
                                      if (isMe) ...[
                                        const SizedBox(width: 4),
                                        _Chip(
                                          label: 'You',
                                          bg: DT.accentSoft,
                                          fg: DT.accentDeep,
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (m.userEmail != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      m.userEmail!,
                                      style: GoogleFonts.manrope(
                                        fontSize: 11,
                                        color: DT.textSecondary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  const SizedBox(height: 2),
                                  Text(
                                    'RM${m.totalPaid.toStringAsFixed(2)} · ${m.paymentCount} payments',
                                    style: GoogleFonts.manrope(
                                      fontSize: 11,
                                      color: DT.textTertiary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_isAdmin && !isMe && !m.isAdmin)
                              GestureDetector(
                                onTap:
                                    () => _removeMember(m.userId, m.userName),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: DT.dangerSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.person_remove_outlined,
                                    size: 18,
                                    color: DT.danger,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared widgets ───────────────────────────────────────────────────────────

/// People invited who have not answered yet, each with a way to withdraw the
/// invite. Nothing is shown when there are none.
class _PendingInvites extends StatelessWidget {
  final List<PendingInvite> invites;
  final void Function(PendingInvite) onCancel;

  const _PendingInvites({required this.invites, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    if (invites.isEmpty) return const SizedBox.shrink();
    final sorted = [...invites]
      ..sort((a, b) => a.invitedAt.compareTo(b.invitedAt));
    return Padding(
      padding: const EdgeInsets.fromLTRB(DS.lg, DS.md, DS.lg, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(DS.md, DS.md, DS.xs, DS.xs),
        decoration: BoxDecoration(
          color: DT.surface,
          border: Border.all(color: DT.border),
          borderRadius: BorderRadius.circular(DS.cardRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Invited · waiting for them to accept',
              style: GoogleFonts.manrope(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: DT.text,
              ),
            ),
            for (final invite in sorted)
              Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 16,
                    color: DT.textSecondary,
                  ),
                  const SizedBox(width: DS.sm),
                  Expanded(
                    child: Text(
                      invite.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.manrope(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: DT.text,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => onCancel(invite),
                    style: TextButton.styleFrom(
                      foregroundColor: DT.danger,
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.manrope(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberAvatar extends ConsumerWidget {
  final String userId;
  final String name;
  final bool isAdmin;
  const _MemberAvatar({
    required this.userId,
    required this.name,
    required this.isAdmin,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photoUrl =
        ref
            .watch(userProfileStreamProvider(userId))
            .valueOrNull
            ?.profileImageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 44,
        height: 44,
        child:
            photoUrl != null && photoUrl.isNotEmpty
                ? Image.network(
                  photoUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _initialsTile(),
                )
                : _initialsTile(),
      ),
    );
  }

  Widget _initialsTile() {
    final initials =
        name
            .trim()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .take(2)
            .map((w) => w[0].toUpperCase())
            .join();
    return Container(
      color: isAdmin ? DT.primarySoft : DT.accentSoft,
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.manrope(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: isAdmin ? DT.primary : DT.accentDeep,
          ),
        ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _IconBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: DT.surface,
        border: Border.all(color: DT.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: DT.text),
    ),
  );
}

class _Chip extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const _Chip({required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(DS.chipRadius),
    ),
    child: Text(
      label,
      style: GoogleFonts.manrope(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    ),
  );
}
