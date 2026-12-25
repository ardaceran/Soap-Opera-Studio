import 'package:flutter/material.dart';
import '../data.dart';
import '../repository.dart';
import '../theme.dart';
import 'home_shell.dart';

/// Create an account or sign in. After the paywall, [plan] is the membership that
/// starts as soon as the account is ready.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.signup = false, this.plan, this.reason});
  final bool signup;
  final Plan? plan;
  final String? reason; // why an account is needed, shown under the title

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  late bool _signup = widget.signup;
  bool _consent = false;
  bool _hide = true;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _enter() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const HomeShell()),
      (_) => false,
    );
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _pass.text;
    if (email.isEmpty || pass.length < 6) {
      _snack('Enter an email and a password of at least 6 characters.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_signup) {
        final hasSession = await Repo.signUp(email, pass);
        if (!hasSession) {
          if (mounted) {
            setState(() => _signup = false);
            _snack('Account created. Click the link in your email, then sign in here.');
          }
          return;
        }
      } else {
        await Repo.signIn(email, pass);
      }
      final plan = widget.plan;
      if (plan != null) await _startPlan(plan);
      if (mounted) _enter();
    } catch (e) {
      if (mounted) _snack(errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The account is ready either way; without the membership it has the free episodes.
  Future<void> _startPlan(Plan plan) async {
    try {
      final now = await Repo.loadAccess();
      if (!now.member) await Repo.startMembership(plan.id);
    } catch (_) {
      if (mounted) {
        _snack('Signed in, but the membership did not start. Try again from Profile.');
      }
    }
  }

  String get _subtitle {
    final plan = widget.plan;
    if (plan != null) {
      return '${plan.name} membership, ${plan.price} ${plan.period}. '
          'It starts when you ${_signup ? 'create your account' : 'sign in'}.';
    }
    return widget.reason ??
        (_signup
            ? 'Watch, vote and write your own series.'
            : 'Sign in to pick up where you left off.');
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = !_busy && (!_signup || _consent);
    return Scaffold(
      appBar: Navigator.of(context).canPop() ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 28),
              children: [
                Text(_signup ? 'Create\nyour account' : 'Welcome\nback',
                    style: display(52)),
                const SizedBox(height: 16),
                Text(
                  _subtitle,
                  style: const TextStyle(color: kSage, fontSize: 16, height: 1.45),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: _hide,
                  onSubmitted: (_) {
                    if (canSubmit) _submit();
                  },
                  decoration: InputDecoration(
                    labelText: 'Password (at least 6 characters)',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _hide ? 'Show password' : 'Hide password',
                      icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                ),
                if (_signup)
                  CheckboxListTile(
                    value: _consent,
                    onChanged: (v) => setState(() => _consent = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'I have read the privacy notice and consent to the processing of my data (KVKK).',
                      style: TextStyle(fontSize: 13, color: kSage),
                    ),
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: canSubmit ? _submit : null,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Text(_signup ? 'Create account' : 'Sign in'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _signup = !_signup),
                  child: Text(_signup
                      ? 'I already have an account'
                      : 'New here? Create an account'),
                ),
                if (_signup)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'You can delete your account and data at any time from Profile.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kSage, fontSize: 12.5),
                    ),
                  ),
                const SizedBox(height: 22),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: kSage),
                  onPressed: _busy ? null : _enter,
                  child: const Text('Look around as a guest'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
