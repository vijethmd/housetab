import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/period.dart';
import '../firebase_options.dart';
import 'house_art.dart';
import 'theme.dart';
import 'widgets.dart';

class HouseScreen extends StatelessWidget {
  const HouseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final house = AppScope.of(context).house;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Header(house: house),
        PageWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: house == null ? const _FindHouse() : _HouseDetails(house: house),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.house});

  final House? house;

  @override
  Widget build(BuildContext context) {
    final house = this.house;
    final count = house?.memberIds.length ?? 0;
    return NightSky(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Column(
            children: [
              Text(
                house?.name ?? 'No house yet',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.headlineSmall?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                house == null
                    ? 'A window lights up for everyone who lives here'
                    : count == 1
                    ? 'Just you so far'
                    : '$count people live here',
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(color: Palette.nightMuted),
              ),
              const SizedBox(height: 24),
              HouseArt(
                lit: [
                  for (final id in house?.memberIds ?? <String>[])
                    context.colors.person(house!.colorIndexOf(id)),
                ],
                width: 172,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown until someone creates or joins a house.
class _FindHouse extends StatefulWidget {
  const _FindHouse();

  @override
  State<_FindHouse> createState() => _FindHouseState();
}

class _FindHouseState extends State<_FindHouse> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _joinButton = GlobalKey<ActionButtonState>();
  final _createButton = GlobalKey<ActionButtonState>();

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _code.text.trim();
    if (code.length != 6) throw const AppError('Enter all six characters of the invite code.');
    FocusScope.of(context).unfocus();
    await AppScope.of(context).joinHouse(code);
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) throw const AppError('Give the house a name first.');
    FocusScope.of(context).unfocus();
    await AppScope.of(context).createHouse(name);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Join a house', style: context.text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Ask someone who already lives there for the invite code.',
              style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('joinCode'),
              controller: _code,
              onSubmitted: (_) => _joinButton.currentState?.press(),
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [_CodeFormatter()],
              style: context.text.titleMedium?.copyWith(letterSpacing: 4),
              decoration: InputDecoration(
                hintText: 'Invite code',
                hintStyle: context.text.bodyLarge?.copyWith(
                  color: context.colors.muted,
                  fontWeight: FontWeight.w400,
                ),
                fillColor: context.colors.page,
              ),
            ),
            const SizedBox(height: 12),
            ActionButton(key: _joinButton, label: 'Join house', onPressed: _join),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Create a house', style: context.text.titleMedium),
            const SizedBox(height: 4),
            Text(
              "You'll get a code to share with the people you live with.",
              style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('houseName'),
              controller: _name,
              onSubmitted: (_) => _createButton.currentState?.press(),
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: 'House name',
                counterText: '',
                fillColor: context.colors.page,
              ),
            ),
            const SizedBox(height: 12),
            ActionButton(key: _createButton, label: 'Create house', onPressed: _create),
          ],
        ),
      ),
    ],
  );
}

class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    final code = text.length > 6 ? text.substring(0, 6) : text;
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: newValue.selection.end.clamp(0, code.length)),
    );
  }
}

class _HouseDetails extends StatelessWidget {
  const _HouseDetails({required this.house});

  final House house;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Invite(house: house),
        const SizedBox(height: 12),
        _Members(house: house),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (app.isOwner) ...[
                ListTile(
                  leading: Icon(Icons.edit_outlined, color: c.muted),
                  title: Text('Rename house', style: context.text.bodyLarge),
                  onTap: () async {
                    final name = await askForText(context, title: 'Rename house', initial: house.name);
                    if (name != null) saveInBackground(app.renameHouse(name));
                  },
                ),
                const Divider(),
              ],
              ListTile(
                leading: Icon(Icons.logout, color: c.danger),
                title: Text('Leave house', style: context.text.bodyLarge?.copyWith(color: c.danger)),
                onTap: () async {
                  final leave = await confirm(
                    context,
                    title: 'Leave ${house.name}?',
                    body:
                        'What you paid stays in the house history and in your own list. '
                        "You won't see the house's expenses unless you join again.",
                    action: 'Leave',
                  );
                  if (leave) saveInBackground(app.leaveHouse());
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Invite extends StatelessWidget {
  const _Invite({required this.house});

  final House house;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Invite code', style: context.text.bodyMedium?.copyWith(color: context.colors.muted)),
        const SizedBox(height: 4),
        Semantics(
          label: house.inviteCode.split('').join(' '),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                house.inviteCode,
                key: const Key('inviteCode'),
                style: context.text.displaySmall?.copyWith(fontSize: 36, letterSpacing: 6),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: house.inviteCode));
                  showMessage('Invite code copied');
                },
                icon: const Icon(Icons.copy_outlined, size: 19),
                label: const Text('Copy'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Builder(
                builder: (context) => OutlinedButton.icon(
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(
                      text: [
                        'Join ${house.name} on HouseTab with the invite code ${house.inviteCode}',
                        ?CloudDatabase.website,
                      ].join('\n'),
                      sharePositionOrigin: shareOrigin(context),
                    ),
                  ),
                  icon: const Icon(Icons.ios_share, size: 19),
                  label: const Text('Share'),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// iPads need to know which button the share menu points at.
Rect? shareOrigin(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}

class _Members extends StatelessWidget {
  const _Members({required this.house});

  final House house;

  Future<void> _remove(BuildContext context, String id) async {
    final app = AppScope.of(context);
    final name = house.nameOf(id);
    final remove = await confirm(
      context,
      title: 'Remove $name?',
      body:
          'What $name paid stays in the house history. The invite code will change, so the old one stops working.',
      action: 'Remove',
    );
    if (remove) saveInBackground(app.removeMember(id));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.colors;
    return ReportLoader(
      period: Period.containing(PeriodKind.month, DateTime.now()),
      forHouse: true,
      builder: (context, loaded) {
        final report = loaded.report;
        final paid = Map.fromEntries(report?.byPerson ?? <MapEntry<String, int>>[]);
        return Panel(
          padding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Paid this month', style: context.text.titleMedium),
              const SizedBox(height: 6),
              for (final id in house.memberIds)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Row(
                    children: [
                      Avatar(name: house.nameOf(id), color: c.person(house.colorIndexOf(id))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              id == app.uid ? '${house.nameOf(id)} (you)' : house.nameOf(id),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyLarge,
                            ),
                            if (id == house.ownerId)
                              Text(
                                'Manages the house',
                                style: context.text.bodySmall?.copyWith(color: c.muted),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (report != null) Amount(paid[id] ?? 0),
                      if (app.isOwner && id != app.uid)
                        PopupMenuButton<void>(
                          tooltip: 'Options for ${house.nameOf(id)}',
                          iconColor: c.muted,
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              onTap: () => _remove(context, id),
                              child: const Text('Remove from house'),
                            ),
                          ],
                        )
                      else
                        SizedBox(width: app.isOwner ? 48 : 12),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
