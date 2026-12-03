import 'package:flutter/material.dart';
import '../repository.dart';
import '../theme.dart';
import 'home_shell.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _signup = false;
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
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HomeShell()),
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
            _snack('Account created. Click the confirmation link in your email, then sign in.');
          }
          return;
        }
      } else {
        await Repo.signIn(email, pass);
      }
      if (mounted) _enter();
    } catch (e) {
      if (mounted) _snack(errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _step(String n, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(width: 30, child: Text(n, style: display(24, color: kBlush))),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: kIvory, fontSize: 15.5, height: 1.35)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = !_busy && (!_signup || _consent);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(28, 36, 28, 28),
              children: [
                Text('Soap\nOpera\nStudio', style: display(64)),
                const SizedBox(height: 18),
                const Text(
                  'Short vertical drama series, written and filmed by AI. '
                  'The audience decides what happens next.',
                  style: TextStyle(color: kSage, fontSize: 16, height: 1.45),
                ),
                const SizedBox(height: 26),
                _step('1', 'Pick a genre, a place and two to four characters.'),
                _step('2', 'AI writes the season and films each episode, with a voice for every character.'),
                _step('3', 'Every episode ends on a cliffhanger. Viewers vote on the next one.'),
                const SizedBox(height: 26),
                FilledButton(
                  onPressed: _busy ? null : _enter,
                  child: const Text('Watch as a guest'),
                ),
                const SizedBox(height: 28),
                Row(children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(_signup ? 'Create an account' : 'Or sign in to make your own',
                        style: const TextStyle(color: kSage, fontSize: 13)),
                  ),
                  const Expanded(child: Divider()),
                ]),
                const SizedBox(height: 18),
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
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: canSubmit ? _submit : null,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Text(_signup ? 'Create account' : 'Sign in'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _signup = !_signup),
                  child: Text(_signup
                      ? 'I already have an account'
                      : 'New here? Create an account'),
                ),
                const SizedBox(height: 6),
                const Text(
                  'You can delete your account and data at any time from Profile.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kSageDim, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
