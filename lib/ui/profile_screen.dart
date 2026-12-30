import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/money.dart';
import 'theme.dart';
import 'widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.colors;
    final profile = app.profile;
    if (profile == null) return const SizedBox.shrink();
    final house = app.house;
    final canChangeCurrency = house == null || app.isOwner;
    final muted = context.text.bodyMedium?.copyWith(color: c.muted);

    return SafeArea(
      bottom: false,
      child: PageWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            Row(
              children: [
                const SizedBox(width: 4),
                Avatar(
                  name: profile.name,
                  size: 60,
                  color: house == null ? c.button : c.person(house.colorIndexOf(profile.uid)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.headlineSmall,
                      ),
                      Text(profile.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Panel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.badge_outlined, color: c.muted),
                    title: Text('Change name', style: context.text.bodyLarge),
                    trailing: Icon(Icons.chevron_right, color: c.muted),
                    onTap: () async {
                      final name = await askForText(context, title: 'Your name', initial: profile.name);
                      if (name != null) saveInBackground(app.updateName(name));
                    },
                  ),
                  const Divider(),
                  ListTile(
                    enabled: canChangeCurrency,
                    leading: Icon(Icons.payments_outlined, color: c.muted),
                    title: Text('Currency', style: context.text.bodyLarge),
                    subtitle: canChangeCurrency
                        ? null
                        : Text(
                            'Set by ${house.nameOf(house.ownerId)} for the whole house',
                            style: context.text.bodySmall?.copyWith(color: c.muted),
                          ),
                    trailing: Text(app.currency, style: muted),
                    onTap: () => _pickCurrency(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.logout, color: c.muted),
                title: Text('Sign out', style: context.text.bodyLarge),
                onTap: app.signOut,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCurrency(BuildContext context) async {
    final app = AppScope.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text('Currency', style: context.text.titleMedium),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                "Amounts you've already added keep their number. They aren't converted.",
                style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
              ),
            ),
            for (final MapEntry(key: code, value: name) in currencies.entries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(name, style: context.text.bodyLarge),
                subtitle: Text(code, style: context.text.bodySmall?.copyWith(color: context.colors.muted)),
                trailing: code == app.currency ? Icon(Icons.check, color: context.colors.accent) : null,
                onTap: () => Navigator.pop(context, code),
              ),
          ],
        ),
      ),
    );
    if (picked != null && picked != app.currency) saveInBackground(app.updateCurrency(picked));
  }
}
