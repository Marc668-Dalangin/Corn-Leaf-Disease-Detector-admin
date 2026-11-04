import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'core/firebase_options.dart';
import 'models/admin_models.dart';
import 'services/admin_data_service.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (details) {
    debugPrint(
      'Widget build failed: ${details.exceptionAsString()}\n${details.stack}',
    );
    return const Material(
      color: Colors.white,
      child: Center(child: Text('This section could not be displayed.')),
    );
  };
  Object? startupError;
  try {
    await Firebase.initializeApp(options: AdminFirebaseOptions.web);
    await AdminAuthService.instance.configureSessionPersistence();
    if (kDebugMode) await AdminAuthService.instance.seedDefaultAdmin();
  } catch (error) {
    startupError = error;
  }
  runApp(AdminApp(startupError: startupError));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, this.startupError});
  final Object? startupError;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Corn Guard Admin',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF5F7F4),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B4D)),
      fontFamily: 'Georgia',
    ),
    home: startupError == null
        ? const AuthGate()
        : _StartupError(startupError!),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: AdminAuthService.instance.authStateChanges,
    initialData: AdminAuthService.instance.currentUser,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        debugPrint('Auth state stream failed: ${snapshot.error}');
        if (AdminAuthService.instance.currentUser != null) {
          return const AdminShell();
        }
        return _StartupError(snapshot.error!);
      }
      if (snapshot.data != null) return const AdminShell();
      if (snapshot.connectionState == ConnectionState.waiting &&
          !snapshot.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return LoginPage(
        securityMessage: AdminAuthService.instance.pendingSignOutMessage,
      );
    },
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.securityMessage});
  final String? securityMessage;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    email.clear();
    password.clear();
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AdminAuthService.instance.signIn(email.text, password.text);
    } catch (value) {
      if (mounted) setState(() => error = value.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _BrandMark(),
              const SizedBox(height: 52),
              Text(
                'Welcome back',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF123C2F),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Sign in to monitor your crop health platform.'),
              const SizedBox(height: 32),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: password,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => submit(),
                decoration: const InputDecoration(
                  labelText: 'Password',
                  prefixIcon: Icon(Icons.lock_outline),
                  border: OutlineInputBorder(),
                ),
              ),
              if (widget.securityMessage != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3D6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    widget.securityMessage!,
                    style: const TextStyle(color: Color(0xFF704900)),
                  ),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: busy ? null : submit,
                  child: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Sign in'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();
  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Icon(Icons.eco, color: Color(0xFF176B4D), size: 34),
      SizedBox(width: 10),
      Text(
        'CORN GUARD',
        style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.bold),
      ),
    ],
  );
}

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});
  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  static const _sessionTimeout = Duration(minutes: 15);
  int index = 0;
  Timer? _sessionTimer;
  final titles = const [
    'Overview',
    'Users',
    'Detection activity',
    'Admin settings',
  ];

  @override
  void initState() {
    super.initState();
    _sessionTimer = Timer(_sessionTimeout, () {
      AdminAuthService.instance.signOut(
        loginMessage: 'Your session has expired. Please log in again.',
      );
    });
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    super.dispose();
  }

  Widget page() => switch (index) {
    0 => const DashboardPage(),
    1 => const UsersPage(),
    2 => const DetectionsPage(),
    _ => const SettingsPage(),
  };

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 850;
    final navigation = _Navigation(
      selected: index,
      onSelected: (value) {
        setState(() => index = value);
        if (compact) Navigator.pop(context);
      },
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          titles[index],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: AdminAuthService.instance.signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      drawer: compact ? Drawer(child: navigation) : null,
      body: Row(
        children: [
          if (!compact) SizedBox(width: 250, child: navigation),
          Expanded(child: page()),
        ],
      ),
    );
  }
}

class _Navigation extends StatelessWidget {
  const _Navigation({required this.selected, required this.onSelected});
  final int selected;
  final ValueChanged<int> onSelected;
  static const labels = ['Overview', 'Users', 'Detections', 'Settings'];
  static const icons = [
    Icons.grid_view_rounded,
    Icons.people_outline,
    Icons.analytics_outlined,
    Icons.settings_outlined,
  ];

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF123C2F),
    padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 14, bottom: 36),
          child: Row(
            children: [
              Icon(Icons.eco, color: Color(0xFFB7E3C6)),
              SizedBox(width: 10),
              Text(
                'CORN GUARD',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < labels.length; i++)
          ListTile(
            leading: Icon(
              icons[i],
              color: selected == i
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFFB7CFC3),
            ),
            title: Text(
              labels[i],
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected == i ? const Color(0xFFF59E0B) : Colors.white,
              ),
            ),
            selected: selected == i,
            selectedTileColor: const Color(0xFF123C2F),
            tileColor: const Color(0xFF123C2F),
            textColor: selected == i ? const Color(0xFFF59E0B) : Colors.white,
            iconColor: selected == i
                ? const Color(0xFFF59E0B)
                : const Color(0xFFB7CFC3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            onTap: () => onSelected(i),
          ),
      ],
    ),
  );
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<List<DetectionRecord>>(
    stream: AdminDataService.instance.watchDetections(),
    initialData: AdminDataService.instance.latestDetections,
    builder: (context, detectionSnap) {
      final records =
          detectionSnap.data ?? AdminDataService.instance.latestDetections;
      if (detectionSnap.hasError && records.isEmpty) {
        debugPrint('Dashboard detections failed: ${detectionSnap.error}');
        return _FirebaseError(detectionSnap.error!);
      }
      if (detectionSnap.connectionState == ConnectionState.waiting &&
          records.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (detectionSnap.hasError) {
        debugPrint('Using cached dashboard detections: ${detectionSnap.error}');
      }
      final healthy = records
          .where((r) => r.diseaseName.toLowerCase().contains('healthy'))
          .length;
      final rejected = records
          .where((r) => r.diseaseName.toLowerCase().contains('not corn'))
          .length;
      final counts = <String, int>{};
      for (final record in records) {
        counts[record.diseaseName] = (counts[record.diseaseName] ?? 0) + 1;
      }
      final today = DateUtils.dateOnly(DateTime.now());
      final lastSevenDays = List.generate(
        7,
        (index) => today.subtract(Duration(days: 6 - index)),
      );
      final detectionsByDay = {for (final day in lastSevenDays) day: 0};
      for (final record in records) {
        final createdAt = record.createdAt;
        if (createdAt == null) continue;
        final day = DateUtils.dateOnly(createdAt);
        if (detectionsByDay.containsKey(day)) {
          detectionsByDay[day] = detectionsByDay[day]! + 1;
        }
      }
      final dailyCounts = [
        for (final day in lastSevenDays)
          _DailyDetectionCount(day, detectionsByDay[day]!),
      ];
      return _Scroll(
        child: SelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _Metric(
                    'Detection results',
                    records.length,
                    Icons.analytics_outlined,
                    const Color(0xFFC77D2B),
                  ),
                  _Metric(
                    'Healthy leaves',
                    healthy,
                    Icons.spa_outlined,
                    const Color(0xFF5F9E62),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _AnalyticsChart(dailyCounts),
              const SizedBox(height: 20),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _Panel(
                    title: 'Disease distribution',
                    child: SizedBox(
                      width: 516,
                      child: counts.isEmpty
                          ? const _Message('No detection data yet.')
                          : SizedBox(
                              height: 108,
                              child: ListView(
                                children: [
                                  for (final item in counts.entries)
                                    _Bar(item.key, item.value, records.length),
                                ],
                              ),
                            ),
                    ),
                  ),
                  _Panel(
                    title: 'Quality signals',
                    child: SizedBox(
                      width: 256,
                      child: Column(
                        children: [
                          _Signal('Non-corn rejections', rejected),
                          _Signal(
                            'Other classifications',
                            records.length - healthy - rejected,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _Panel(
                title: 'Recent detection activity',
                child: _DetectionList(records.take(6).toList()),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DailyDetectionCount {
  const _DailyDetectionCount(this.day, this.count);

  final DateTime day;
  final int count;
}

class _AnalyticsChart extends StatelessWidget {
  const _AnalyticsChart(this.dailyCounts);

  final List<_DailyDetectionCount> dailyCounts;

  @override
  Widget build(BuildContext context) {
    final maxCount = dailyCounts.fold<int>(
      0,
      (maximum, item) => item.count > maximum ? item.count : maximum,
    );
    final total = dailyCounts.fold<int>(
      0,
      (totalCount, item) => totalCount + item.count,
    );
    final busiestDay = dailyCounts.reduce((a, b) => a.count >= b.count ? a : b);
    final today = DateUtils.dateOnly(DateTime.now());
    final scaleMaximum = maxCount == 0 ? 4 : ((maxCount + 3) ~/ 4) * 4;
    final middleTick = (scaleMaximum / 2).ceil();
    const forest = Color(0xFF176B4D);
    const muted = Color(0xFF718079);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE1E9E2)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0C173C2F),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF4EC),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: forest,
                  size: 25,
                ),
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Detection analytics',
                      style: TextStyle(
                        color: Color(0xFF123C2F),
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'A closer look at your crop health activity',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F7F2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE5EDE5)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_today_rounded, size: 13, color: forest),
                    SizedBox(width: 7),
                    Text(
                      '7 DAYS',
                      style: TextStyle(
                        color: forest,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: .7,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 480;
              final stats = [
                _AnalyticsStat(
                  label: 'DETECTIONS',
                  value: '$total',
                  icon: Icons.camera_alt_outlined,
                  color: forest,
                ),
                _AnalyticsStat(
                  label: 'DAILY AVERAGE',
                  value: (total / 7).toStringAsFixed(1),
                  icon: Icons.show_chart_rounded,
                  color: const Color(0xFF3977A5),
                ),
                _AnalyticsStat(
                  label: 'BUSIEST DAY',
                  value: maxCount == 0
                      ? '—'
                      : DateFormat('EEE').format(busiestDay.day),
                  icon: Icons.emoji_events_outlined,
                  color: const Color(0xFFC17A26),
                ),
              ];
              return Row(
                children: [
                  for (var index = 0; index < stats.length; index++) ...[
                    if (index > 0) const SizedBox(width: 10),
                    Expanded(child: _AnalyticsStatCard(stats[index], compact)),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Text(
                'Detection volume',
                style: TextStyle(
                  color: Color(0xFF243C31),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Color(0xFF4EAA70),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              const Text(
                'Results per day',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFCFA),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFEDF1ED)),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 150,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        height: 119,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _AxisLabel('$scaleMaximum'),
                            _AxisLabel('$middleTick'),
                            const _AxisLabel('0'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Column(
                          children: [
                            SizedBox(
                              height: 119,
                              child: Stack(
                                children: [
                                  const Positioned.fill(
                                    child: CustomPaint(
                                      painter: _AnalyticsGridPainter(),
                                    ),
                                  ),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final item in dailyCounts)
                                        Expanded(
                                          child: _AnalyticsBar(
                                            item: item,
                                            scaleMaximum: scaleMaximum,
                                            isToday: DateUtils.isSameDay(
                                              item.day,
                                              today,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              children: [
                                for (final item in dailyCounts)
                                  Expanded(
                                    child: _AnalyticsDayLabel(
                                      day: item.day,
                                      isToday: DateUtils.isSameDay(
                                        item.day,
                                        today,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 35, top: 9),
                  child: Divider(height: 1, color: Color(0xFFE7ECE7)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: Color(0xFF8A978E),
              ),
              SizedBox(width: 6),
              Text(
                'Counts are based on recorded detection dates.',
                style: TextStyle(color: Color(0xFF8A978E), fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnalyticsStat {
  const _AnalyticsStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class _AnalyticsStatCard extends StatelessWidget {
  const _AnalyticsStatCard(this.stat, this.compact);

  final _AnalyticsStat stat;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 76),
    padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 13, vertical: 11),
    decoration: BoxDecoration(
      color: const Color(0xFFF6F9F6),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFEBF0EB)),
    ),
    child: Row(
      children: [
        if (!compact) ...[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: stat.color.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(stat.icon, size: 17, color: stat.color),
          ),
          const SizedBox(width: 9),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                stat.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF77847B),
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  letterSpacing: .45,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stat.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: stat.color,
                  fontSize: compact ? 17 : 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AxisLabel extends StatelessWidget {
  const _AxisLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: Color(0xFF9AA59D),
      fontSize: 10,
      fontWeight: FontWeight.w500,
    ),
  );
}

class _AnalyticsBar extends StatelessWidget {
  const _AnalyticsBar({
    required this.item,
    required this.scaleMaximum,
    required this.isToday,
  });

  final _DailyDetectionCount item;
  final int scaleMaximum;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    const plotHeight = 119.0;
    final barHeight = item.count == 0
        ? 3.0
        : (plotHeight * item.count / scaleMaximum).clamp(5.0, plotHeight);
    final barWidth = MediaQuery.sizeOf(context).width < 520 ? 18.0 : 25.0;
    final color = isToday ? const Color(0xFFE2A642) : const Color(0xFF3F9B63);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomCenter,
      children: [
        if (isToday)
          Positioned(
            top: 0,
            bottom: 0,
            child: Container(
              width: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5E3),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          width: barWidth,
          height: barHeight,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isToday
                  ? const [Color(0xFFF2C76E), Color(0xFFD8902E)]
                  : const [Color(0xFF70C184), Color(0xFF318454)],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: .2),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
        ),
        Positioned(
          bottom: barHeight + 5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: isToday
                  ? const Color(0xFFFFF0D5)
                  : const Color(0xFFEAF4EC),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '${item.count}',
              style: TextStyle(
                color: isToday
                    ? const Color(0xFF9A641D)
                    : const Color(0xFF276443),
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnalyticsDayLabel extends StatelessWidget {
  const _AnalyticsDayLabel({required this.day, required this.isToday});

  final DateTime day;
  final bool isToday;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 5),
    padding: const EdgeInsets.symmetric(vertical: 3),
    decoration: isToday
        ? BoxDecoration(
            color: const Color(0xFFFFF5E3),
            borderRadius: BorderRadius.circular(8),
          )
        : null,
    child: Column(
      children: [
        Text(
          DateFormat('E').format(day),
          style: TextStyle(
            color: isToday ? const Color(0xFF9A641D) : const Color(0xFF56645B),
            fontSize: 10,
            fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          DateFormat('M/d').format(day),
          style: const TextStyle(color: Color(0xFF9AA59D), fontSize: 9),
        ),
      ],
    ),
  );
}

class _AnalyticsGridPainter extends CustomPainter {
  const _AnalyticsGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE9EFE9)
      ..strokeWidth = 1;
    for (var index = 0; index < 3; index++) {
      final y = size.height * index / 2;
      canvas.drawLine(
        Offset.zero.translate(0, y),
        Offset(size.width, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AnalyticsGridPainter oldDelegate) => false;
}

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  String query = '';
  final Set<String> _deletingUserIds = <String>{};
  final Set<String> _deletedUserIds = <String>{};

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ManagedUser>>(
    stream: AdminDataService.instance.watchUsers(),
    initialData: AdminDataService.instance.usersById.values.toList(),
    builder: (context, snap) {
      final availableUsers =
          snap.data ?? AdminDataService.instance.usersById.values.toList();
      if (snap.hasError && availableUsers.isEmpty) {
        debugPrint('Users stream failed: ${snap.error}');
        return _FirebaseError(snap.error!);
      }
      if (snap.connectionState == ConnectionState.waiting &&
          availableUsers.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snap.hasError) debugPrint('Using cached users: ${snap.error}');
      final users = availableUsers
          .where((user) => !_deletedUserIds.contains(user.uid))
          .where(
            (u) => '${u.username} ${u.email}'.toLowerCase().contains(
              query.toLowerCase(),
            ),
          )
          .toList();
      return _Scroll(
        child: Column(
          children: [
            TextField(
              onChanged: (value) => setState(() => query = value),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search users',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            _Panel(
              title: '${users.length} users',
              child: users.isEmpty
                  ? const _Message('No users match this search.')
                  : Column(
                      children: [
                        for (final user in users)
                          _UserRow(
                            user: user,
                            isDeleting: _deletingUserIds.contains(user.uid),
                            onDelete: () => deleteUser(user),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      );
    },
  );

  Future<void> deleteUser(ManagedUser user) async {
    if (_deletingUserIds.contains(user.uid)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete user?'),
        content: Text(
          'This permanently removes ${user.username}, their detection records, and profile.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deletingUserIds.add(user.uid));
    try {
      await AdminDataService.instance.deleteUser(user.uid);
      if (mounted) {
        AdminDataService.instance.removeUserDetectionsLocally(user.uid);
        setState(() => _deletedUserIds.add(user.uid));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'User profile and all detection records purged from database.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Deletion failed'),
            content: Text(_deleteErrorMessage(error)),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingUserIds.remove(user.uid));
    }
  }

  String _deleteErrorMessage(Object error) {
    final errorText = error.toString().toLowerCase();
    if (error is FirebaseException &&
        const {
          'unavailable',
          'network-request-failed',
          'deadline-exceeded',
        }.contains(error.code)) {
      return 'A network issue prevented deletion. Check your connection and try again.';
    }
    if (errorText.contains('unavailable') ||
        errorText.contains('network-request-failed') ||
        errorText.contains('timed out')) {
      return 'A network issue affected one or more deletion steps. Check your connection and retry; any remaining user data may still exist.';
    }
    return 'The user and their data could not be deleted. $error';
  }
}

class DetectionsPage extends StatefulWidget {
  const DetectionsPage({super.key});

  @override
  State<DetectionsPage> createState() => _DetectionsPageState();
}

class _DetectionsPageState extends State<DetectionsPage> {
  late final Stream<List<DetectionRecord>> _detectionStream;
  late final Future<Map<String, ManagedUser>> _usersFuture;

  @override
  void initState() {
    super.initState();
    _detectionStream = AdminDataService.instance.watchDetections();
    _usersFuture = AdminDataService.instance.loadUsersById();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<DetectionRecord>>(
    stream: _detectionStream,
    initialData: AdminDataService.instance.latestDetections,
    builder: (context, detectionSnap) {
      final availableRecords =
          detectionSnap.data ?? AdminDataService.instance.latestDetections;
      if (detectionSnap.hasError && availableRecords.isEmpty) {
        debugPrint('Detection records stream failed: ${detectionSnap.error}');
        return _FirebaseError(detectionSnap.error!);
      }
      if (detectionSnap.connectionState == ConnectionState.waiting &&
          availableRecords.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (detectionSnap.hasError) {
        debugPrint('Using cached detection records: ${detectionSnap.error}');
      }
      final records = [...availableRecords]
        ..sort(
          (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
            a.createdAt ?? DateTime(0),
          ),
        );
      return FutureBuilder<Map<String, ManagedUser>>(
        future: _usersFuture,
        builder: (context, userSnap) {
          if (userSnap.hasError) {
            debugPrint('Detection user lookup failed: ${userSnap.error}');
          }
          return _DetectionRecordsList(
            records: records,
            users: (userSnap.data ?? AdminDataService.instance.usersById).values
                .toList(),
          );
        },
      );
    },
  );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance
        .collection('admin_users')
        .doc(AdminAuthService.instance.currentUser?.uid)
        .get()
        .then((doc) {
          if (mounted) {
            email.text =
                doc.data()?['email'] as String? ??
                AdminAuthService.instance.currentUser?.email ??
                '';
          }
        });
  }

  @override
  Widget build(BuildContext context) => _Scroll(
    child: _Panel(
      title: 'Admin credentials',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Update the email and password used to access this console.',
            ),
            const SizedBox(height: 24),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New password',
                helperText: 'At least 8 characters',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: busy ? null : save,
              icon: const Icon(Icons.save_outlined),
              label: Text(busy ? 'Saving...' : 'Save credentials'),
            ),
          ],
        ),
      ),
    ),
  );
  Future<void> save() async {
    setState(() => busy = true);
    try {
      await AdminAuthService.instance.updateCredentials(
        email: email.text,
        password: password.text,
      );
      password.clear();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Credentials updated.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class _Scroll extends StatelessWidget {
  const _Scroll({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(padding: const EdgeInsets.all(28), child: child);
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(21),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE3E8E2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty)
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF123C2F),
            ),
          ),
        if (title.isNotEmpty) const SizedBox(height: 17),
        child,
      ],
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, this.icon, this.color);
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 229,
    child: _Panel(
      title: '',
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: .12),
            foregroundColor: color,
            child: Icon(icon),
          ),
          const SizedBox(width: 13),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$value',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(label, style: const TextStyle(color: Colors.black54)),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.value, this.max);
  final String label;
  final int value;
  final int max;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text('$value', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 5),
        LinearProgressIndicator(
          value: max == 0 ? 0 : value / max,
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
          color: const Color(0xFF3F9B63),
          backgroundColor: const Color(0xFFE4EEE6),
        ),
      ],
    ),
  );
}

class _Signal extends StatelessWidget {
  const _Signal(this.label, this.value);
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 17),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          '$value',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
      ],
    ),
  );
}

class _DetectionList extends StatelessWidget {
  const _DetectionList(this.items);
  final List<DetectionRecord> items;

  Map<String, List<DetectionRecord>> _groupByUser() {
    final groups = <String, List<DetectionRecord>>{};
    for (final item in items) {
      final key = item.uid.isNotEmpty
          ? item.uid
          : item.email.isNotEmpty
          ? item.email
          : item.username.isNotEmpty
          ? item.username
          : 'unknown';
      groups.putIfAbsent(key, () => <DetectionRecord>[]).add(item);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, ManagedUser>>(
    future: AdminDataService.instance.loadUsersById(),
    initialData: AdminDataService.instance.usersById,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        debugPrint('Recent detection user lookup failed: ${snapshot.error}');
      }
      final usersById = {
        ...AdminDataService.instance.usersById,
        ...?snapshot.data,
      };
      String userLabel(DetectionRecord item) {
        final user = usersById[item.uid];
        final profileUsername = user?.username.trim() ?? '';
        final name =
            profileUsername.isNotEmpty && profileUsername != 'Unnamed user'
            ? user!.username
            : user?.displayName.isNotEmpty == true
            ? user!.displayName
            : item.username.isNotEmpty
            ? item.username
            : item.email.isNotEmpty
            ? item.email
            : 'Unknown User';
        final email = user?.email.isNotEmpty == true ? user!.email : item.email;
        return email.isNotEmpty && email != name ? '$name · $email' : name;
      }

      if (items.isEmpty) return const _Message('No detection records yet.');
      return SizedBox(
        height: 210,
        child: ListView(
          children: [
            for (final group in _groupByUser().entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  '${userLabel(group.value.first)} · ${group.value.length} detection${group.value.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF176B4D),
                  ),
                ),
              ),
              for (final item in group.value)
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 12),
                  leading: _DetectionThumb(item),
                  title: Text(item.diseaseName),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${(item.confidence * 100).toStringAsFixed(1)}% confidence · '
                        '${item.createdAt == null ? 'Timestamp unavailable' : DateFormat('MMM d, yyyy, h:mm:ss a').format(item.createdAt!.toLocal())}',
                      ),
                      if (item.secondaryDiseaseName != null)
                        Text(
                          'Secondary: ${item.secondaryDiseaseName}'
                          '${item.secondaryConfidence == null ? '' : ' · ${(item.secondaryConfidence! * 100).toStringAsFixed(1)}%'}',
                        ),
                    ],
                  ),
                  isThreeLine: true,
                ),
            ],
          ],
        ),
      );
    },
  );
}

class _DetectionRecordsList extends StatelessWidget {
  const _DetectionRecordsList({required this.records, required this.users});

  final List<DetectionRecord> records;
  final List<ManagedUser> users;

  Map<String, List<DetectionRecord>> _groupByUser() {
    final groups = <String, List<DetectionRecord>>{};
    for (final record in records) {
      final key = record.uid.isNotEmpty
          ? record.uid
          : record.email.isNotEmpty
          ? 'email:${record.email}'
          : 'unknown';
      groups.putIfAbsent(key, () => <DetectionRecord>[]).add(record);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) return const _Message('No detection records yet.');

    final usersByUid = {
      ...AdminDataService.instance.usersById,
      for (final user in users) user.uid: user,
    };
    final groups = _groupByUser().entries.toList();

    return ListView.builder(
      padding: const EdgeInsets.all(28),
      itemCount: groups.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _Panel(
              title: '${records.length} detection records',
              child: Text('${groups.length} user accounts'),
            ),
          );
        }
        final group = groups[index - 1];
        return _UserDetectionTile(
          userKey: group.key,
          user: usersByUid[group.key],
          records: group.value,
        );
      },
    );
  }
}

class _UserDetectionTile extends StatelessWidget {
  const _UserDetectionTile({
    required this.userKey,
    required this.user,
    required this.records,
  });

  final String userKey;
  final ManagedUser? user;
  final List<DetectionRecord> records;

  @override
  Widget build(BuildContext context) {
    final firstRecord = records.firstOrNull;
    final profileUsername = user?.username.trim() ?? '';
    final displayName = user?.displayName.trim() ?? '';
    final email = user?.email.trim().isNotEmpty == true
        ? user!.email.trim()
        : firstRecord?.email.trim() ?? '';
    final username =
        profileUsername.isNotEmpty && profileUsername != 'Unnamed user'
        ? profileUsername
        : displayName.isNotEmpty
        ? displayName
        : firstRecord?.username.trim().isNotEmpty == true
        ? firstRecord!.username.trim()
        : email.isNotEmpty
        ? email
        : 'Unknown User';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey<String>('detection-account-$userKey'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        title: Text(
          '${email.isNotEmpty && email != username ? '$username • $email' : username} — ${records.length} Scan${records.length == 1 ? '' : 's'}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF123C2F),
            fontWeight: FontWeight.bold,
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: records.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No detection records available.'),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: records
                        .map((record) => _DetectionResultRow(record: record))
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DetectionResultRow extends StatefulWidget {
  const _DetectionResultRow({required this.record});

  final DetectionRecord record;

  @override
  State<_DetectionResultRow> createState() => _DetectionResultRowState();
}

class _DetectionResultRowState extends State<_DetectionResultRow> {
  bool _hovered = false;

  Future<String> _resolveImageUrl() {
    final imageUrl = widget.record.imageUrl.trim();
    final parsedUrl = Uri.tryParse(imageUrl);
    if (parsedUrl != null &&
        (parsedUrl.scheme == 'http' || parsedUrl.scheme == 'https')) {
      return Future.value(imageUrl);
    }

    final storagePath = widget.record.storagePath.trim();
    final referencePath = storagePath.isNotEmpty ? storagePath : imageUrl;
    if (referencePath.isEmpty) {
      return Future.error(
        StateError('No uploaded image is linked to this scan.'),
      );
    }

    final storage = FirebaseStorage.instance;
    final reference = referencePath.startsWith('gs://')
        ? storage.refFromURL(referencePath)
        : storage.ref(referencePath);
    return reference.getDownloadURL();
  }

  void _showPhoto() {
    showDialog<void>(
      context: context,
      builder: (context) => _DetectionPhotoDialog(
        record: widget.record,
        imageUrl: widget.record.imageBase64.trim().isNotEmpty
            ? null
            : _resolveImageUrl(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detectedAt = widget.record.createdAt;
    final dateLabel = detectedAt == null
        ? 'Date unavailable'
        : DateFormat('MMM d, yyyy • h:mm a').format(detectedAt.toLocal());
    final confidenceBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F2E8),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${(widget.record.confidence * 100).toStringAsFixed(1)}% Confidence',
        style: const TextStyle(
          color: Color(0xFF176B4D),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final date = Text(
      dateLabel,
      textAlign: TextAlign.right,
      style: const TextStyle(color: Color(0xFF66736C), fontSize: 13),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final disease = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.record.diseaseName,
              maxLines: compact ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF26332C),
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (widget.record.secondaryDiseaseName != null) ...[
              const SizedBox(height: 4),
              Text(
                'Secondary: ${widget.record.secondaryDiseaseName}'
                '${widget.record.secondaryConfidence == null ? '' : ' · ${(widget.record.secondaryConfidence! * 100).toStringAsFixed(1)}%'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF66736C), fontSize: 13),
              ),
            ],
          ],
        );
        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: SizedBox(
            width: double.infinity,
            child: Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: _hovered ? const Color(0xFFF6FAF7) : Colors.white,
              elevation: 0.5,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: const BorderSide(color: Color(0xFFE5E9E6)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          disease,
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              confidenceBadge,
                              date,
                              OutlinedButton.icon(
                                onPressed: _showPhoto,
                                icon: const Icon(Icons.image_outlined),
                                label: const Text('See photo/image'),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: disease),
                          const SizedBox(width: 16),
                          confidenceBadge,
                          const SizedBox(width: 20),
                          SizedBox(width: 190, child: date),
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            onPressed: _showPhoto,
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('See photo/image'),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DetectionPhotoDialog extends StatelessWidget {
  const _DetectionPhotoDialog({required this.record, required this.imageUrl});

  final DetectionRecord record;
  final Future<String>? imageUrl;

  String get _imageName {
    final source = record.storagePath.trim().isNotEmpty
        ? record.storagePath.trim()
        : record.imageUrl.trim();
    final path = Uri.tryParse(source)?.path ?? source.split('?').first;
    return path.split('/').where((part) => part.isNotEmpty).lastOrNull ??
        (record.imageBase64.isNotEmpty
            ? 'Uploaded scan image'
            : record.diseaseName);
  }

  Widget _imageContent() {
    if (record.imageBase64.isNotEmpty) {
      try {
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: Image.memory(
            base64Decode(record.imageBase64),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox(
              height: 120,
              child: Center(child: Text('Unable to display this image.')),
            ),
          ),
        );
      } on FormatException catch (error) {
        debugPrint('Stored detection image is not valid base64: $error');
        return const SizedBox(
          height: 120,
          child: Center(child: Text('Unable to display this image.')),
        );
      }
    }

    final imageUrl = this.imageUrl;
    if (imageUrl == null) {
      return const SizedBox(
        height: 120,
        child: Center(child: Text('No image is saved for this scan.')),
      );
    }

    return FutureBuilder<String>(
      future: imageUrl,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 240,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          debugPrint('Unable to resolve detection image: ${snapshot.error}');
          return const SizedBox(
            height: 120,
            child: Center(child: Text('Unable to load this image.')),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: Image.network(
            snapshot.data!,
            fit: BoxFit.contain,
            errorBuilder: (_, error, _) {
              debugPrint('Unable to display detection image: $error');
              return const SizedBox(
                height: 120,
                child: Center(child: Text('Unable to load this image.')),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Scan photo'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 620),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Image: $_imageName'),
            const SizedBox(height: 6),
            Text('Detection: ${record.diseaseName}'),
            const SizedBox(height: 4),
            Text(
              'Confidence: ${(record.confidence * 100).toStringAsFixed(1)}%',
            ),
            if (record.secondaryDiseaseName != null) ...[
              const SizedBox(height: 4),
              Text(
                'Secondary diagnosis: ${record.secondaryDiseaseName}'
                '${record.secondaryConfidence == null ? '' : ' (${(record.secondaryConfidence! * 100).toStringAsFixed(1)}% confidence)'}',
              ),
            ],
            const SizedBox(height: 16),
            _imageContent(),
          ],
        ),
      ),
    ),
    actions: [
      TextButton.icon(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
        label: const Text('Exit'),
      ),
    ],
  );
}

class _DetectionThumb extends StatelessWidget {
  const _DetectionThumb(this.item);
  final DetectionRecord item;

  @override
  Widget build(BuildContext context) {
    final fallback = CircleAvatar(
      backgroundColor: const Color(0xFFE7F2E8),
      child: Icon(
        item.diseaseName.toLowerCase().contains('healthy')
            ? Icons.spa_outlined
            : Icons.warning_amber_outlined,
        color: const Color(0xFF176B4D),
      ),
    );
    if (item.imageUrl.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        item.imageUrl,
        width: 47,
        height: 47,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.isDeleting,
    required this.onDelete,
  });
  final ManagedUser user;
  final bool isDeleting;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: CircleAvatar(
      child: Text(user.username.isEmpty ? '?' : user.username[0].toUpperCase()),
    ),
    title: Text(user.username),
    subtitle: Text(
      '${user.email}\nJoined ${user.createdAt == null ? 'Unknown' : '${user.createdAt!.day}/${user.createdAt!.month}/${user.createdAt!.year}'}',
    ),
    isThreeLine: true,
    trailing: IconButton(
      tooltip: 'Delete user',
      onPressed: isDeleting ? null : onDelete,
      icon: isDeleting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.delete_outline, color: Colors.redAccent),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Text(text, style: const TextStyle(color: Colors.black54)),
    ),
  );
}

class _StartupError extends StatelessWidget {
  const _StartupError(this.error);
  final Object error;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: _Message(
      'Firebase initialization failed. Check the web configuration and reload.\n$error',
    ),
  );
}

class _FirebaseError extends StatelessWidget {
  const _FirebaseError(this.error);
  final Object error;

  @override
  Widget build(BuildContext context) =>
      _Message(AdminDataService.instance.describeError(error));
}
