import 'package:flutter/material.dart';
import 'package:limitlesstrading/chat_screen.dart';
import 'package:limitlesstrading/courses_page.dart';
import 'package:limitlesstrading/settings_page.dart';
import 'package:limitlesstrading/signals_page.dart';
import 'package:limitlesstrading/tips_page.dart';
import 'live_trading_page.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int index = 0;

  final screens = const [
    CoursesPage(),
    TipsPage(),
    SignalsPage(),
    LiveTradingPage(),
    SettingsPage(),
  ];

  final items = const <_NavItemData>[
    _NavItemData(icon: Icons.school_rounded,         label: 'كورسات'),
    _NavItemData(icon: Icons.video_library_outlined, label: 'نصايح'),
    _NavItemData(icon: Icons.trending_up_rounded,    label: 'توصيات'),
    _NavItemData(icon: Icons.show_chart_rounded,     label: 'تداول'),
    _NavItemData(icon: Icons.settings_rounded,       label: 'إعدادات'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: index, children: screens),

      bottomNavigationBar: _PillNavBar(
        items: items,
        selectedIndex: index,
        onChanged: (i) => setState(() => index = i),
      ),

      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: FloatingActionButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ChatScreen()),
          ),
          child: const Icon(Icons.chat_bubble_outline),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }
}

/* ====== Data ====== */
class _NavItemData {
  final IconData icon;
  final String label;
  const _NavItemData({required this.icon, required this.label});
}

/* ====== Pill Nav Bar ====== */
class _PillNavBar extends StatelessWidget {
  final List<_NavItemData> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const _PillNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        // قللنا الهوامش لتفادي أي ضيق في الشاشات الصغيرة
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Container(
          height: 60,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFF1B1B1F),
            borderRadius: BorderRadius.circular(32),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 20,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: List.generate(items.length, (i) {
              final data = items[i];
              final selected = i == selectedIndex;

              // الأكتيف بياخد Flex=2 والباقي 1
              return Expanded(
                flex: selected ? 2 : 1,
                child: _PillNavItem(
                  data: data,
                  selected: selected,
                  onTap: () => onChanged(i),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/* ====== Single Item ====== */
class _PillNavItem extends StatelessWidget {
  final _NavItemData data;
  final bool selected;
  final VoidCallback onTap;

  const _PillNavItem({
    super.key,
    required this.data,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(28),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white.withOpacity(.06) : Colors.transparent,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (selected)
              const Positioned(
                top: -6,
                left: 10,
                child: _OrangeDot(),
              ),

            // نحجم المحتوى تلقائيًا لو المساحة ضاقت
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      data.icon,
                      size: 22,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: selected
                          ? const SizedBox(width: 6, key: ValueKey('sp'))
                          : const SizedBox.shrink(key: ValueKey('sp0')),
                    ),
                    // اللابل بحد أقصى للعرض + أنيميشن حجم ناعم
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: selected
                          ? ConstrainedBox(
                        key: const ValueKey('label'),
                        constraints: const BoxConstraints(maxWidth: 88),
                        child: Text(
                          data.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.1,
                            fontSize: 11.5,
                          ),
                        ),
                      )
                          : const SizedBox.shrink(key: ValueKey('empty')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrangeDot extends StatelessWidget {
  const _OrangeDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: const BoxDecoration(
        color: Color(0xFFFFA000),
        shape: BoxShape.circle,
      ),
    );
  }
}
