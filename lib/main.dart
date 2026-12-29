import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'db.dart';
import 'pages.dart';
import 'utils.dart';

void main() => runApp(const TahdeerApp());

class TahdeerApp extends StatelessWidget {
  const TahdeerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'تحضير الطلاب',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimary, primary: kPrimary),
        scaffoldBackgroundColor: const Color(0xFFF5F6FF),
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          backgroundColor: kPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE2E4F3))),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: kPrimary,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: Color(0xFFE0E2FF),
        ),
      ),
      home: const Root(),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  String? _email;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await Db.I.openSession();
    await Db.I.purgeExpired();
    if (!mounted) return;
    setState(() {
      _email = e;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_email == null) {
      return AuthScreen(onDone: (e) => setState(() => _email = e));
    }
    return HomeShell(
      key: ValueKey(_email),
      email: _email!,
      onLogout: () async {
        await Db.I.logout();
        setState(() => _email = null);
      },
    );
  }
}

// ======================= الدخول والتسجيل =======================
class AuthScreen extends StatefulWidget {
  final ValueChanged<String> onDone;
  const AuthScreen({super.key, required this.onDone});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  bool _register = false, _busy = false, _hide = true;
  String _iso = 'ET';

  String? _gmail(String? v) =>
      RegExp(r'^[\w.+-]+@gmail\.com$', caseSensitive: false).hasMatch((v ?? '').trim())
          ? null
          : 'أدخل بريد Gmail صحيحاً';

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final email = _email.text.trim().toLowerCase();
    String? error;
    if (_register) {
      error = await Db.I.register(
        name: _name.text,
        email: email,
        phone: _phone.text,
        dialIso: _iso,
        password: _pass.text,
      );
    } else {
      final ok = await Db.I.login(email, _pass.text);
      error = ok ? null : 'البريد أو كلمة المرور غير صحيحة';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (error == null) {
      widget.onDone(email);
    } else {
      snack(context, error);
    }
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final acc = await GoogleSignIn(scopes: const ['email']).signIn();
      if (acc != null) {
        final mail = acc.email.toLowerCase();
        await Db.I.loginWithGoogle(mail, acc.displayName ?? mail);
        if (mounted) widget.onDone(mail);
        return;
      }
    } catch (_) {
      if (mounted) snack(context, 'تعذّر الدخول بحساب Google. تحقق من إعداد OAuth');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgot() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _ForgotDialog());
    if (ok == true && mounted) snack(context, 'تم تغيير كلمة المرور، سجّل الدخول الآن');
  }

  @override
  Widget build(BuildContext context) {
    final countryList = sortedCountries();
    return Scaffold(
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: kGradient),
            padding: const EdgeInsets.only(top: 60, bottom: 40),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                child: Image.asset('assets/icon/app_icon.png', height: 90),
              ),
              const SizedBox(height: 12),
              const Text('تحضير الطلاب',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Form(
                    key: _form,
                    child: Column(
                      children: [
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: false, label: Text('تسجيل الدخول')),
                            ButtonSegment(value: true, label: Text('حساب جديد')),
                          ],
                          selected: {_register},
                          onSelectionChanged: (v) => setState(() => _register = v.first),
                        ),
                        const SizedBox(height: 20),
                        if (_register) ...[
                          TextFormField(
                            controller: _name,
                            decoration: const InputDecoration(labelText: 'الاسم الثلاثي', prefixIcon: Icon(Icons.person_outline)),
                            validator: (v) => (v ?? '').trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length >= 3
                                ? null
                                : 'اكتب الاسم الثلاثي',
                          ),
                          const SizedBox(height: 14),
                        ],
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'البريد الإلكتروني (Gmail)', prefixIcon: Icon(Icons.email_outlined)),
                          validator: _gmail,
                        ),
                        if (_register) ...[
                          const SizedBox(height: 14),
                          Row(children: [
                            Expanded(
                              flex: 5,
                              child: DropdownButtonFormField<String>(
                                value: _iso,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'مفتاح الدولة'),
                                items: countryList
                                    .map((c) => DropdownMenuItem<String>(
                                          value: c[0],
                                          child: Text('${c[1]} (${c[2]})', overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => _iso = v ?? 'ET'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 4,
                              child: TextFormField(
                                controller: _phone,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                                validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length >= 6 ? null : 'رقم غير صحيح',
                              ),
                            ),
                          ]),
                        ],
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _pass,
                          obscureText: _hide,
                          decoration: InputDecoration(
                            labelText: 'كلمة المرور',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_hide ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setState(() => _hide = !_hide),
                            ),
                          ),
                          validator: (v) => (v ?? '').length >= 6 ? null : '6 أحرف على الأقل',
                        ),
                        if (!_register)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(onPressed: _forgot, child: const Text('هل نسيت كلمة المرور؟')),
                          ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(_register ? 'إنشاء الحساب' : 'دخول'),
                        ),
                        const SizedBox(height: 16),
                        Row(children: const [
                          Expanded(child: Divider()),
                          Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('أو')),
                          Expanded(child: Divider()),
                        ]),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _google,
                          icon: const Icon(Icons.g_mobiledata, size: 30),
                          label: Text(_register ? 'إنشاء حساب بحساب Google' : 'الدخول بحساب Google'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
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
    );
  }
}

class _ForgotDialog extends StatefulWidget {
  const _ForgotDialog();
  @override
  State<_ForgotDialog> createState() => _ForgotDialogState();
}

class _ForgotDialogState extends State<_ForgotDialog> {
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();

  Future<void> _reset() async {
    if (_pass.text.length < 6) {
      snack(context, 'كلمة المرور 6 أحرف على الأقل');
      return;
    }
    final ok = await Db.I.resetPassword(_email.text, _phone.text, _pass.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      snack(context, 'البيانات لا تطابق حساباً مسجلاً');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('استعادة كلمة المرور'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _email, decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
          const SizedBox(height: 10),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف المسجل')),
          const SizedBox(height: 10),
          TextField(controller: _pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _reset, child: const Text('تغيير')),
      ],
    );
  }
}

// ======================= الشاشة الرئيسية =======================
class HomeShell extends StatefulWidget {
  final String email;
  final VoidCallback onLogout;
  const HomeShell({super.key, required this.email, required this.onLogout});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const HomePage(),
      const StudentsPage(),
      const ArchivePage(),
      SettingsPage(email: widget.email, onLogout: widget.onLogout),
    ];
    return Scaffold(
      body: pages[_i],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'الطلاب'),
          NavigationDestination(icon: Icon(Icons.archive_outlined), selectedIcon: Icon(Icons.archive), label: 'الأرشيف'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'الإعدادات'),
        ],
      ),
    );
  }
}
