import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../data/browser.dart' if (dart.library.js_interop) '../data/browser_web.dart';
import 'house_art.dart';
import 'theme.dart';
import 'widgets.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _button = GlobalKey<ActionButtonState>();
  bool _creating = true;
  bool _showPassword = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final app = AppScope.of(context);
    final email = _email.text.trim();
    if (_creating) {
      await app.signUp(name: _name.text.trim(), email: email, password: _password.text);
    } else {
      await app.signIn(email: email, password: _password.text);
    }
    TextInput.finishAutofillContext();
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      showMessage('Type your email above first, then tap "Forgot password?" again.');
      return;
    }
    try {
      await AppScope.of(context).sendPasswordReset(email);
      showMessage('If $email has an account, a reset link is on its way.');
    } catch (e) {
      showMessage(describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = context.colors.people;
    return AnnotatedRegion(
      value: statusBarOver(context.colors.night),
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NightSky(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                    child: Column(
                      children: [
                        Text('HouseTab', style: context.text.headlineSmall?.copyWith(color: Colors.white)),
                        const SizedBox(height: 4),
                        Text(
                          'One running total for everyone at home',
                          textAlign: TextAlign.center,
                          style: context.text.bodyMedium?.copyWith(color: Palette.nightMuted),
                        ),
                        const SizedBox(height: 28),
                        HouseArt(lit: people.take(3).toList(), width: 172),
                      ],
                    ),
                  ),
                ),
              ),
              PageWidth(
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                    child: AutofillGroup(
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (inIphoneBrowserTab) const _AddToHomeScreen(),
                            Text(
                              _creating ? 'Create your account' : 'Welcome back',
                              style: context.text.headlineSmall,
                            ),
                            const SizedBox(height: 20),
                            if (_creating) ...[
                              TextFormField(
                                key: const Key('name'),
                                controller: _name,
                                maxLength: 40,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.name],
                                decoration: const InputDecoration(labelText: 'Your name', counterText: ''),
                                validator: (v) =>
                                    v!.trim().isEmpty ? 'Enter the name your housemates know' : null,
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextFormField(
                              key: const Key('email'),
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(labelText: 'Email'),
                              validator: (v) => v!.contains('@') ? null : 'Enter your email address',
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const Key('password'),
                              controller: _password,
                              obscureText: !_showPassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _button.currentState?.press(),
                              autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                              decoration: InputDecoration(
                                labelText: 'Password',
                                helperText: _creating ? 'At least 8 characters' : null,
                                suffixIcon: IconButton(
                                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                                  onPressed: () => setState(() => _showPassword = !_showPassword),
                                  icon: Icon(
                                    _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                    color: context.colors.muted,
                                  ),
                                ),
                              ),
                              validator: (v) => _creating && v!.length < 8
                                  ? 'Use at least 8 characters'
                                  : v!.isEmpty
                                  ? 'Enter your password'
                                  : null,
                            ),
                            const SizedBox(height: 20),
                            ActionButton(
                              key: _button,
                              label: _creating ? 'Create account' : 'Sign in',
                              onPressed: _submit,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                TextButton(
                                  onPressed: () => setState(() {
                                    _creating = !_creating;
                                    // A fresh button, without the other form's error.
                                    _button = GlobalKey();
                                  }),
                                  child: Text(_creating ? 'I already have an account' : 'Create an account'),
                                ),
                                if (!_creating)
                                  TextButton(
                                    onPressed: _resetPassword,
                                    child: const Text('Forgot password?'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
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
}

/// Shown before signing in, because the Home Screen version keeps its own
/// sign-in, apart from the browser's.
class _AddToHomeScreen extends StatelessWidget {
  const _AddToHomeScreen();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Panel(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.ios_share, size: 22, color: context.colors.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Open it like an app', style: context.text.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  "Tap Share, then Add to Home Screen. If you can't see Share, tap ••• first. "
                  'Do this now, so you only sign in once.',
                  style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
