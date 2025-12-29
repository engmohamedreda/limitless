// lib/settings_page.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kPrimary = Color(0xFF6A0DAD);
const _kPrimaryDark = Color(0xFF5510A3);
const _kSoftBg = Color(0xFFF8F6FF);

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with SingleTickerProviderStateMixin {
  // ===== Controllers =====
  final current = TextEditingController();
  final newPass = TextEditingController();

  final _formPassKey = GlobalKey<FormState>();
  bool _changing = false;

  // Theme
  ThemeMode _selectedMode = AppTheme.mode.value;

  // Header pulse
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _selectedMode = AppTheme.mode.value;
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    current.dispose();
    newPass.dispose();
    super.dispose();
  }

  // ===== Helpers =====
  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ));

  Future<void> _reauthenticate(String currentPassword) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('لا يوجد مستخدم مسجل دخول.');
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw Exception('لا يمكن إعادة التوثيق بدون بريد المستخدم.');
    }
    final cred =
    EmailAuthProvider.credential(email: email, password: currentPassword);
    await user.reauthenticateWithCredential(cred);
  }

  Future<void> _changePassword() async {
    if (!_formPassKey.currentState!.validate()) return;
    setState(() => _changing = true);
    try {
      await _reauthenticate(current.text.trim());
      await FirebaseAuth.instance.currentUser!
          .updatePassword(newPass.text.trim());
      current.clear();
      newPass.clear();
      _toast('تم تحديث كلمة المرور بنجاح');
    } on FirebaseAuthException catch (e) {
      _toast('فشل تغيير كلمة المرور: ${e.message ?? e.code}');
    } catch (e) {
      _toast('فشل تغيير كلمة المرور: $e');
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> _logout() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تأكيد الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حسابك؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (go == true) {
      await FirebaseAuth.instance.signOut();
    }
  }

  // ===== UI =====
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: _kSoftBg,
      appBar: AppBar(
        elevation: 0,
        title: const Text('الإعدادات'),
        foregroundColor: Colors.white,
        flexibleSpace: AnimatedBuilder(
          animation: _pulse,
          builder: (_, __) {
            final t = _pulse.value;
            final c1 = Color.lerp(_kPrimary, _kPrimaryDark, t)!;
            final c2 = Color.lerp(const Color(0xFF7B24D8), _kPrimary, 1 - t)!;
            return Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c1, c2],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            );
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // ===== Profile Header Card =====
          _ProfileHeader(user: user),

          const SizedBox(height: 14),
          _SectionCard(
            title: 'المظهر',
            subtitle: 'اختر وضع التطبيق',
            leading: const Icon(Icons.brightness_6_rounded),
            child: _ThemeModeChips(
              value: _selectedMode,
              onChanged: (m) async {
                setState(() => _selectedMode = m);
                await AppTheme.set(m);
                _toast('تم تطبيق المظهر');
              },
            ),
          ),

          const SizedBox(height: 14),
          _SectionCard(
            title: 'الأمان',
            subtitle: 'تغيير كلمة السر',
            leading: const Icon(Icons.lock_reset_rounded),
            child: Form(
              key: _formPassKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: current,
                    obscureText: true,
                    decoration: _input('كلمة السر الحالية', Icons.lock_outline),
                    validator: (v) =>
                    (v == null || v.isEmpty) ? 'أدخل كلمة السر الحالية' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: newPass,
                    obscureText: true,
                    decoration: _input('كلمة السر الجديدة', Icons.key_rounded,
                        helper:
                        '٨ أحرف على الأقل ويفضل أرقام/رموز لمزيد من الأمان'),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.length < 8) return 'كلمة السر قصيرة';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _changing ? null : _changePassword,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: _changing
                          ? const SizedBox(
                        width: 18,
                        height: 18,
                        child:
                        CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                          : const Icon(Icons.check_circle_rounded),
                      label: const Text('تغيير كلمة السر',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout_rounded, color: Colors.red),
            label: const Text('تسجيل الخروج',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.red),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              backgroundColor: isDark ? Colors.red.withOpacity(.06) : Colors.transparent,
            ),
            onPressed: _logout,
          ),
        ],
      ),
    );
  }

  InputDecoration _input(String label, IconData icon, {String? helper}) {
    return InputDecoration(
      labelText: label,
      helperText: helper,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.black12.withOpacity(.1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.black12.withOpacity(.1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _kPrimary, width: 1.2),
      ),
    );
  }
}

/* ---------- Profile Header ---------- */
class _ProfileHeader extends StatelessWidget {
  final User? user;
  const _ProfileHeader({required this.user});

  @override
  Widget build(BuildContext context) {
    final email = user?.email ?? 'guest@limitless';
    final name = email.split('@').first;
    final initials = name.isNotEmpty ? name[0].toUpperCase() : 'L';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF7B24D8), _kPrimary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(color: _kPrimary.withOpacity(.18), blurRadius: 20, offset: const Offset(0, 10)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(.1), blurRadius: 12)],
            ),
            child: Text(
              initials,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _kPrimary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 2),
                Text(email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              tooltip: 'نسخ البريد',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ البريد')));
              },
              icon: const Icon(Icons.copy_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------- Theme Chips ---------- */
class _ThemeModeChips extends StatelessWidget {
  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;
  const _ThemeModeChips({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget chip(ThemeMode m, String text, IconData icon) {
      final selected = value == m;
      return ChoiceChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Text(text),
          ],
        ),
        selected: selected,
        onSelected: (_) => onChanged(m),
        selectedColor: _kPrimary,
        labelStyle: TextStyle(color: selected ? Colors.white : null),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(ThemeMode.system, 'حسب النظام', Icons.phonelink_setup_rounded),
        chip(ThemeMode.light, 'فاتح', Icons.wb_sunny_rounded),
        chip(ThemeMode.dark, 'داكن', Icons.nightlight_round),
      ],
    );
  }
}

/* ---------- Section Card ---------- */
class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? leading;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).cardColor,
        border: Border.all(color: Colors.black12.withOpacity(isDark ? .18 : .08)),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withOpacity(.04),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null)
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(
                      colors: [Color(0xFFEDE4FF), Color(0xFFD6C3FF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: IconTheme(
                    data: const IconThemeData(color: _kPrimary),
                    child: leading!,
                  ),
                ),
              if (leading != null) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(color: Colors.grey.shade600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/* ---------- Theme controller ---------- */
class AppTheme {
  static const _key = 'themeMode';
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.system);

  static Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    final s = sp.getString(_key);
    if (s == 'light') mode.value = ThemeMode.light;
    if (s == 'dark') mode.value = ThemeMode.dark;
    if (s == 'system') mode.value = ThemeMode.system;
  }

  static Future<void> set(ThemeMode m) async {
    mode.value = m;
    final sp = await SharedPreferences.getInstance();
    final str = switch (m) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      _ => 'system'
    };
    await sp.setString(_key, str);
  }
}
