import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;
import '../../app/app.dart';
import '../../app/theme.dart';
import '../../shared/session.dart';
import '../catalog/cloud.dart';
import '../catalog/domain/catalog.dart';
import '../player/handler.dart';

const callback = 'com.pulsemusic.app://auth';
const useGoogle = bool.fromEnvironment('ENABLE_GOOGLE');

class Bootstrap extends StatefulWidget {
  final SharedPreferences prefs;
  final PulseHandler handler;
  final SupabaseClient? client;
  const Bootstrap(this.prefs, this.handler, this.client, {super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  StreamSubscription<AuthState>? listener;
  Session? session;
  bool recovery = false, waiting = false;
  Future<void> pending = Future.value();
  @override
  void initState() {
    super.initState();
    final auth = widget.client?.auth;
    listener = auth?.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.passwordRecovery) {
          setState(() => recovery = true);
          return;
        }
        if (state.event == AuthChangeEvent.signedOut) {
          leave();
        }
        if (state.event == AuthChangeEvent.signedIn && state.session != null) {
          enter();
        }
      },
      onError: (Object _) {
        if (auth.currentSession?.isExpired ?? false) leave();
      },
    );
    if (auth?.currentUser != null || widget.prefs.getBool('guest') == true) {
      enter();
    }
  }

  void leave() {
    widget.prefs.setBool('guest', false);
    widget.handler.save();
    widget.handler.session = null;
    widget.handler.stop();
    if (mounted) {
      setState(() {
        session = null;
        waiting = false;
        recovery = false;
      });
    }
  }

  void enter() {
    final client = widget.client, uid = client?.auth.currentUser?.id;
    final scope = '${client == null ? 'demo' : 'cloud'}-${uid ?? 'guest'}';
    if (session?.scope == scope || waiting) return;
    widget.prefs.setBool('guest', uid == null);
    setState(() => waiting = true);
    pending = pending.then((_) async {
      final next = Session(
        client == null ? DemoCatalog() : CloudCatalog(client),
        prefs: widget.prefs,
        scope: scope,
        account: uid == null ? null : AccountRepository(client!, uid),
      );
      next.logout = () async {
        if (uid != null) {
          await client!.auth.signOut(scope: SignOutScope.local);
        } else {
          leave();
        }
      };
      await widget.handler.attach(next);
      if (mounted && waiting && uid == client?.auth.currentUser?.id) {
        setState(() {
          session = next;
          waiting = false;
        });
      }
    });
  }

  @override
  void dispose() {
    listener?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!recovery && session != null && !waiting) {
      final s = session!;
      return ProviderScope(
        key: ValueKey(s.scope),
        overrides: [sessionProvider.overrideWith((ref) => s..init())],
        child: const Pulse(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: pulseTheme(),
      home: waiting
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : Welcome(
              widget.client,
              enter,
              recovery: recovery,
              done: () {
                setState(() => recovery = false);
                enter();
              },
              key: ValueKey(recovery),
            ),
    );
  }
}

enum Mode { welcome, login, register, forgot, reset }

class Welcome extends StatefulWidget {
  final SupabaseClient? client;
  final VoidCallback guest, done;
  final bool recovery;
  const Welcome(
    this.client,
    this.guest, {
    required this.done,
    this.recovery = false,
    super.key,
  });
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  late Mode mode = widget.recovery ? Mode.reset : Mode.welcome;
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String? message;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void change(Mode m) => setState(() {
    mode = m;
    message = null;
    password.clear();
  });
  Future<void> submit({bool google = false}) async {
    if (busy) return;
    final mail = email.text.trim(), pass = password.text;
    if (!google &&
        mode != Mode.reset &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) {
      setState(() => message = 'Enter your email address.');
      return;
    }
    if (!google &&
        mode != Mode.forgot &&
        pass.length < 8 &&
        mode != Mode.login) {
      setState(() => message = 'Use at least 8 characters.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final auth = widget.client!.auth;
      if (google) {
        await auth.signInWithOAuth(OAuthProvider.google, redirectTo: callback);
        return;
      }
      switch (mode) {
        case Mode.login:
          await auth.signInWithPassword(email: mail, password: pass);
        case Mode.register:
          await auth.signUp(
            email: mail,
            password: pass,
            emailRedirectTo: callback,
          );
          message = 'Check your inbox to verify your email.';
        case Mode.forgot:
          await auth.resetPasswordForEmail(mail, redirectTo: callback);
          message = 'Check your inbox for a reset link.';
        case Mode.reset:
          await auth.updateUser(UserAttributes(password: pass));
          if (mounted) widget.done();
        case Mode.welcome:
          break;
      }
    } on AuthException {
      message = 'Unable to continue. Check your details and verify your email.';
    } catch (_) {
      message = 'Check your network and try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final welcome = mode == Mode.welcome;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (welcome)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: AspectRatio(
                        aspectRatio: 1.4,
                        child: Image.asset(
                          'assets/images/0.jpg',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  const Row(
                    children: [
                      Icon(Icons.graphic_eq, color: mint),
                      Text(
                        '  P U L S E   M U S I C',
                        style: TextStyle(
                          color: mint,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    [
                      'Find your sound',
                      'Welcome back',
                      'Create account',
                      'Reset password',
                      'New password',
                    ][mode.index],
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (welcome) ...[
                    Text(
                      widget.client == null
                          ? 'Explore six original instrumentals. Your playlists and favorites stay on this device.'
                          : 'Discover new artists and build your library.',
                      style: const TextStyle(color: muted, fontSize: 16),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: widget.guest,
                      child: const Text('Continue as guest'),
                    ),
                    if (widget.client != null)
                      OutlinedButton(
                        onPressed: () => change(Mode.login),
                        child: const Text('Sign in'),
                      ),
                  ] else ...[
                    if (mode != Mode.reset)
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                    const SizedBox(height: 12),
                    if (mode != Mode.forgot)
                      TextField(
                        controller: password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (message != null) Text(message!),
                    if (busy)
                      const LinearProgressIndicator()
                    else
                      FilledButton(
                        onPressed: submit,
                        child: Text(
                          [
                            '',
                            'Sign in',
                            'Register',
                            'Send reset link',
                            'Save password',
                          ][mode.index],
                        ),
                      ),
                    if (mode == Mode.login) ...[
                      if (useGoogle)
                        OutlinedButton(
                          onPressed: () => submit(google: true),
                          child: const Text('Continue with Google'),
                        ),
                      TextButton(
                        onPressed: () => change(Mode.register),
                        child: const Text('Create account'),
                      ),
                      TextButton(
                        onPressed: () => change(Mode.forgot),
                        child: const Text('Forgot password?'),
                      ),
                    ],
                    if (mode != Mode.reset)
                      TextButton(
                        onPressed: () => change(
                          mode == Mode.login ? Mode.welcome : Mode.login,
                        ),
                        child: const Text('Back'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
