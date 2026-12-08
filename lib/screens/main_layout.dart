import '../siakad/api.dart';
import '../widgets/markaz_components.dart';
import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'quran_screen.dart';
import 'settings_screen.dart';
import 'siakad_portal_screen.dart';
import 'calendar_screen.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});
  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  // Dibuat malas agar peluncuran beranda umum (serta tes widget tanpa dotenv)
  // tidak menginisialisasi SantriApi sebelum tab SIAKAD/Akun dibuka.
  SantriApi? _api;
  SantriApi _ensureApi() => _api ??= SantriApi();
  Json? _me;
  bool _authenticated = false;
  int _hasil = 0;
  int _featureRequest = 0;
  String? _requestedFeature;
  int _logoutSignal = 0;
  int _selectedIndex = 0;
  final Set<int> _visited = {0};

  @override
  void dispose() {
    _api?.dispose();
    super.dispose();
  }

  void _onItemTapped(int index) {
    setState(() {
      _visited.add(index);
      _selectedIndex = index;
    });
  }

  void _openSiakadFeature(String title) {
    setState(() {
      _requestedFeature = title;
      _featureRequest++;
      _visited.add(2);
      _selectedIndex = 2;
    });
  }

  Future<void> _refreshProfile() async {
    try {
      final api = _ensureApi();
      if (await api.restore()) {
        final data = obj(await api.call('/api/santri/me'));
        if (data['santri'] != null && mounted) {
          setState(() {
            _me = data;
            _authenticated = true;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    if (_visited.contains(2)) {
      setState(() => _logoutSignal++);
      return;
    }
    try {
      await _api?.logout();
    } finally {
      if (mounted) {
        setState(() {
          _me = null;
          _authenticated = false;
        });
      }
    }
  }

  Widget _page(int index) {
    switch (index) {
      case 0:
        return HomeScreen(
            santriLoggedIn: _authenticated,
            onOpenSiakad: () => _onItemTapped(2),
            onOpenFeature: _openSiakadFeature,
            onSantriLoaded: (data) {
              if (mounted && data != null) {
                setState(() {
                  _me = data;
                  _authenticated = true;
                });
              }
            },
            onOpenResults: () {
              _hasil++;
              _onItemTapped(2);
            });
      case 1:
        return const QuranScreen();
      case 2:
        return SiakadPortalScreen(
            api: _ensureApi(),
            resultRequest: _hasil,
            featureRequest: _featureRequest,
            requestedFeature: _requestedFeature,
            logoutSignal: _logoutSignal,
            onAuth: (ok) {
              if (mounted) {
                setState(() {
                  _authenticated = ok;
                  if (!ok) _me = null;
                });
              }
            },
            onMeChanged: (data, api) {
              if (mounted) {
                setState(() {
                  _api ??= api;
                  _me = data;
                });
              }
            },
            isActive: _selectedIndex == 2,
            onExit: () => _onItemTapped(0));
      case 3:
        return const CalendarScreen();
      default:
        return SettingsScreen(
          me: _me,
          api: _me != null ? _ensureApi() : _api,
          onRefresh: _refreshProfile,
          onLogout: _logout,
          onLoginTap: () => _onItemTapped(2),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        // Public launch must not initialize the portal or its login.
        children: List.generate(5,
            (i) => _visited.contains(i) ? _page(i) : const SizedBox.shrink()),
      ),
      bottomNavigationBar: MarkazNavigation(
          index: _selectedIndex,
          onSelect: _onItemTapped,
          items: const [
            (Icons.home_rounded, 'Beranda'),
            (Icons.menu_book_rounded, 'Al-Qur’an'),
            (Icons.school_rounded, 'SIAKAD'),
            (Icons.calendar_month_rounded, 'Kalender'),
            (Icons.person_rounded, 'Akun'),
          ]),
    );
  }
}
