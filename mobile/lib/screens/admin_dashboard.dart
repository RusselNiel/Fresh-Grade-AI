import 'dart:math' as math;
import 'dart:convert';
import 'dart:ui' show ImageFilter;
import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import '../core/theme_controller.dart';
import '../home/home_page.dart';
import '../services/api_service.dart';

// ============================================================================
// FRESH GRADE AI — ADMIN DASHBOARD (100% REAL APPLE QUALITY ANALYTICS & FLOATING UI)
// Fully Null-Safe & Dart2JS Web-Compatible (Fix for 'Symbol(dartx.fold)' error)
// ============================================================================

const _primaryForest = Color(0xFF0D3B2E);
const _brandEmerald = Color(0xFF10B981);
const _freshGreen = Color(0xFF10B981);
const _utilityAmber = Color(0xFFF59E0B);
const _cullCoral = Color(0xFFEF4444);
class _ScanRecord {
  final String user, grade, date;
  final int? confidence;
  final int? id;
  const _ScanRecord(this.user, this.grade, this.confidence, this.date, {this.id});
}

class _AdminUser {
  final int id;
  final String name, username, email, role;
  bool active;
  _AdminUser(this.id, this.name, this.username, this.email, this.role, this.active);
}

const _navSections = <String>[
  'Overview',
  'Users',
  'Scan Records',
  'Analytics & Reports',
  'Settings',
];

const _navIcons = <IconData>[
  Icons.grid_view_rounded,
  Icons.people_outline_rounded,
  Icons.document_scanner_outlined,
  Icons.analytics_outlined,
  Icons.tune_rounded,
];

Color _gradeColor(String grade) => switch (grade) {
      'A+' => _freshGreen,
      'B+' => _utilityAmber,
      'C+' => _cullCoral,
      _ => Colors.grey,
    };

String _gradeLabel(String grade) => switch (grade) {
      'A+' => 'Fresh',
      'B+' => 'Neutral',
      'C+' => 'Rotten',
      _ => 'Unknown',
    };

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  bool? _dashboardDarkMode;

  bool get _isDark =>
      _dashboardDarkMode ?? (Theme.of(context).brightness == Brightness.dark);

  ThemeData get _dashboardTheme {
    final inherited = Theme.of(context);
    final brightness = _isDark ? Brightness.dark : Brightness.light;
    if (inherited.brightness == brightness) return inherited;

    return ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _primaryForest,
        brightness: brightness,
      ),
      useMaterial3: inherited.useMaterial3,
    );
  }

  void _toggleTheme() {
    final next = !_isDark;
    setState(() => _dashboardDarkMode = next);
    ThemeController.toggle();
  }

  Color get _slateDark =>
      _isDark ? const Color(0xFFEAF0F6) : const Color(0xFF0F172A);
  Color get _slateMuted =>
      _isDark ? const Color(0xFFA7B5C8) : const Color(0xFF64748B);
  Color get _bgLight =>
      _isDark ? const Color(0xFF0D1420) : const Color(0xFFF8FAFC);
  Color get _surfaceWhite =>
      _isDark ? const Color(0xFF182332) : const Color(0xFFFFFFFF);
  Color get _borderLight =>
      _isDark ? const Color(0xFF344458) : const Color(0xFFE2E8F0);
  Color get _forestInk =>
      _isDark ? const Color(0xFFA7F3D0) : const Color(0xFF0D3B2E);
  Color get _raisedSurface =>
      _isDark ? const Color(0xFF223145) : const Color(0xFFF1F5F9);
  Color get _errorSurface =>
      _isDark ? const Color(0xFF3F232E) : const Color(0xFFFEF2F2);
  Color get _greenBadge =>
      _isDark ? const Color(0xFF173F35) : const Color(0xFFD1FAE5);
  Color get _greenBadgeText =>
      _isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46);
  Color get _blueBadge =>
      _isDark ? const Color(0xFF203D62) : const Color(0xFFDBEAFE);
  Color get _blueBadgeText =>
      _isDark ? const Color(0xFFBFDBFE) : const Color(0xFF1E40AF);
  Color get _skyBadge =>
      _isDark ? const Color(0xFF1A3B50) : const Color(0xFFE0F2FE);
  Color get _skyBadgeText =>
      _isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1);
  Color get _redBadge =>
      _isDark ? const Color(0xFF482732) : const Color(0xFFFEE2E2);
  Color get _redBadgeText =>
      _isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B);
  Color get _amberBadge =>
      _isDark ? const Color(0xFF4A3823) : const Color(0xFFFEF3C7);
  Color get _amberBadgeText =>
      _isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309);

  int _selectedNav = 3; // Focus on Analytics & Reports
  bool _sidebarExpanded = true;
  String _timeframeRange = 'Last 7 Days';
  String _chartVelocityMode = 'Daily'; // or 'Weekly'
  String _searchFilter = '';
  String _scanGradeFilter = 'All';
  String _userStatusFilter = 'All';

  // Live PostgreSQL States
  final _users = <_AdminUser>[];
  final _userSummaries = <Map<String, dynamic>>[];
  final _dailyData = <Map<String, dynamic>>[];
  final _topOperators = <Map<String, dynamic>>[];
  final _gradeCounts = <String, int>{'A+': 0, 'B+': 0, 'C+': 0};
  int _totalDetections = 0;
  int _uniqueScanners = 0;

  bool _loadingAnalytics = true;
  bool _loadingUsers = false;
  bool _updatingUserStatus = false;
  String? _analyticsError;
  String? _usersError;
  DateTime? _lastSyncTime;

  @override
  void initState() {
    super.initState();
    _refreshAllData();
  }

  Future<void> _refreshAllData() async {
    await Future.wait([
      _fetchAnalyticsTelemetry(),
      _fetchRegisteredUsers(),
    ]);
  }

  // --------------------------------------------------------------------------
  // FASTAPI: GET /auth/admin/analytics
  // --------------------------------------------------------------------------
  Future<void> _fetchAnalyticsTelemetry() async {
    if (!mounted) return;
    setState(() {
      _loadingAnalytics = true;
      _analyticsError = null;
    });

    try {
      final token = await ApiService.getAccessToken();
      if (token == null || token.isEmpty) {
        throw Exception('Your admin session is missing. Please sign in again.');
      }

      final response = await http.get(
        Uri.parse('${ApiService.baseUrl}/auth/admin/analytics'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 25));

      final decoded = jsonDecode(response.body);

      if (response.statusCode != 200 || decoded is! Map || decoded['status'] != 'success') {
        final err = decoded is Map
            ? (decoded['detail'] ?? decoded['message'] ?? 'Unable to load analytics from the database')
            : 'Error ${response.statusCode}: Unable to load analytics';
        throw Exception(err.toString());
      }

      final summaries = decoded['user_summaries'];
      if (summaries is! List) throw Exception('Update the local backend to enable user summaries.');
      final gradesMap = decoded['grades'] as Map? ?? {};
      final dailyList = (decoded['daily'] as List? ?? []);
      final topList = (decoded['top_users'] as List? ?? []);

      if (mounted) {
        setState(() {
          _userSummaries
            ..clear()
            ..addAll(summaries.whereType<Map>().map((r) => Map<String, dynamic>.from(r)));

          _gradeCounts['A+'] = (gradesMap['A+'] as num?)?.toInt() ?? 0;
          _gradeCounts['B+'] = (gradesMap['B+'] as num?)?.toInt() ?? 0;
          _gradeCounts['C+'] = (gradesMap['C+'] as num?)?.toInt() ?? 0;

          _totalDetections = (decoded['total_detections'] as num?)?.toInt() ?? 0;
          _uniqueScanners = (decoded['unique_scanners'] as num?)?.toInt() ?? 0;

          _dailyData.clear();
          _dailyData.addAll(dailyList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));

          _topOperators.clear();
          _topOperators.addAll(topList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));

          _loadingAnalytics = false;
          _lastSyncTime = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _analyticsError = e.toString().replaceFirst('Exception: ', '');
          _loadingAnalytics = false;
        });
      }
    }
  }

  // --------------------------------------------------------------------------
  // FASTAPI: GET /auth/users
  // --------------------------------------------------------------------------
  Future<void> _fetchRegisteredUsers() async {
    if (!mounted) return;
    setState(() {
      _loadingUsers = true;
      _usersError = null;
    });

    try {
      final token = await ApiService.getAccessToken();
      if (token == null || token.isEmpty) throw Exception('Admin session missing.');

      final response = await http.get(
        Uri.parse('${ApiService.baseUrl}/auth/users'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 20));

      final decoded = jsonDecode(response.body);

      if (response.statusCode == 200 && decoded is Map && decoded['status'] == 'success') {
        final list = (decoded['users'] as List? ?? []);
        if (mounted) {
          setState(() {
            _users.clear();
            _users.addAll(list.whereType<Map>().map((u) {
              final first = (u['first_name'] ?? '').toString().trim();
              final last = (u['last_name'] ?? '').toString().trim();
              final fullName = '$first $last'.trim();
              final uname = (u['username'] ?? '').toString();
              return _AdminUser(
                (u['id'] as num).toInt(),
                fullName.isEmpty ? uname : fullName,
                uname,
                (u['email'] ?? '').toString(),
                (u['role'] ?? 'user').toString(),
                u['is_active'] == true,
              );
            }));
            _loadingUsers = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _usersError = decoded is Map ? (decoded['message'] ?? 'Users error').toString() : 'Error';
            _loadingUsers = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _usersError = e.toString();
          _loadingUsers = false;
        });
      }
    }
  }

  // --------------------------------------------------------------------------
  // FASTAPI: PATCH /auth/users/{id}/status
  // --------------------------------------------------------------------------
  Future<void> _toggleUserActiveStatus(_AdminUser user) async {
    final actionWord = user.active ? 'Deactivate' : 'Activate';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Theme(
        data: _dashboardTheme,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('$actionWord ${user.username}?'),
          content: Text('This changes the account status in PostgreSQL (`users.is_active = ${!user.active}`).'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: _slateMuted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: user.active ? _cullCoral : _freshGreen,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(actionWord),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted || _updatingUserStatus) return;

    setState(() => _updatingUserStatus = true);

    try {
      final token = await ApiService.getAccessToken();
      final response = await http.patch(
        Uri.parse('${ApiService.baseUrl}/auth/users/${user.id}/status'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'is_active': !user.active}),
      ).timeout(const Duration(seconds: 15));

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 && decoded is Map && decoded['status'] == 'success') {
        _showToast(decoded['message'] ?? 'Status updated successfully.');
        await _fetchRegisteredUsers();
      } else {
        final err = decoded is Map ? (decoded['detail'] ?? decoded['message']) : 'Failed to update';
        _showToast('Update failed: $err');
      }
    } catch (e) {
      _showToast('Network error: $e');
    } finally {
      if (mounted) setState(() => _updatingUserStatus = false);
    }
  }

  Future<void> _viewUserDetails(_AdminUser user) async {
    int page = 1;
    Future<Map> load(int page) async {
      final token = await ApiService.getAccessToken();
      if (token == null || token.isEmpty) throw Exception('Please sign in again.');
      final response = await http.get(
        Uri.parse('${ApiService.baseUrl}/auth/admin/users/${user.id}/details?page=$page'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 25));
      final data = jsonDecode(response.body);
      if (response.statusCode != 200 || data is! Map || data['status'] != 'success') {
        throw Exception('Unable to load user details.');
      }
      return data;
    }
    Future<Map> pending = load(page);
    final format = await showDialog<String>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: Text(user.name),
        content: SizedBox(width: 640, child: FutureBuilder<Map>(
          future: pending,
          builder: (ctx, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Unable to load user details.'),
                TextButton(onPressed: () => update(() { pending = load(page); }), child: const Text('Retry')),
              ]);
            }
            final data = snapshot.data!;
            final u = data['user'] as Map;
            final counts = data['counts'] as Map;
            final history = data['history'] as List;
            final total = (data['total'] as num).toInt();
            String value(String key) => u[key]?.toString() ?? 'Not provided';
            return SingleChildScrollView(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
              children: [
                Text('@${value('username')}'), Text(value('email')),
                Text('Account: ${value('role')} | ${u['is_active'] == true ? 'Active' : 'Inactive'} | ${u['is_verified'] == true ? 'Verified' : 'Unverified'}'),
                Text('Last login: ${u['last_login_at'] == null ? 'Never recorded' : _formatDateText(value('last_login_at'))}'),
                const Divider(),
                for (final key in ['profile_role','province','municipality','barangay','purok'])
                  Text('${key == 'profile_role' ? 'Occupation' : key}: ${value(key)}'),
                const Divider(),
                Text('Total saved predictions: $total', style: const TextStyle(fontWeight: FontWeight.bold)),
                Wrap(spacing: 8, children: [for (final g in ['A+','B+','C+'])
                  Chip(label: Text('$g ${_gradeLabel(g)}: ${counts[g] ?? 0}'))]),
                const Divider(),
                const Text('Prediction history', style: TextStyle(fontWeight: FontWeight.bold)),
                if (history.isEmpty) const Text('No saved predictions.'),
                for (final r in history) ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.circle, color: _gradeColor(r['grade']?.toString() ?? '')),
                  title: Text('#${r['id']} — ${r['grade'] ?? 'Unknown'} ${r['quality_status'] ?? ''}'),
                  subtitle: Text(_formatDateText(r['created_at']?.toString() ?? '')),
                  trailing: Text(r['confidence'] is num ? '${((r['confidence'] as num) <= 1 ? (r['confidence'] as num)*100 : (r['confidence'] as num)).toStringAsFixed(1)}%' : 'N/A'),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Previous page', onPressed: page > 1 ? () => update(() { page--; pending = load(page); }) : null, icon: const Icon(Icons.chevron_left)),
                  Text('Page $page'),
                  IconButton(tooltip: 'Next page', onPressed: page*50 < total ? () => update(() { page++; pending = load(page); }) : null, icon: const Icon(Icons.chevron_right)),
                ]),
              ],
            ));
          },
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'csv'), child: const Text('CSV')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'pdf'), child: const Text('PDF')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      )));
    if (!mounted || format == null) return;
    await _exportReport(asPdf: format == 'pdf', onlyUser: user.username);
  }

  String _formatDateText(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw.isEmpty ? 'Unknown' : raw;
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${pad(dt.month)}-${pad(dt.day)} ${pad(dt.hour)}:${pad(dt.minute)}';
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _primaryForest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // --------------------------------------------------------------------------
  // REPORT EXPORT
  // --------------------------------------------------------------------------
  bool _exportingReport = false;

  Future<void> _exportCSVReport() => _exportReport(asPdf: false);

  Future<void> _exportPDFSummary() => _exportReport(asPdf: true);

  Future<void> _exportReport({required bool asPdf, String? onlyUser}) async {
    if (_exportingReport) return;

    _exportingReport = true;
    try {
      final token = await ApiService.getAccessToken();
      if (token == null || token.isEmpty) throw Exception('Please sign in again.');
      Future<Map> load(Map<String, dynamic> filters) async {
        final response = await http.post(
          Uri.parse('${ApiService.baseUrl}/auth/admin/export-predictions'),
          headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
          body: jsonEncode(filters),
        ).timeout(const Duration(seconds: 90));
        final data = jsonDecode(response.body);
        if (response.statusCode != 200 || data is! Map || data['status'] != 'success') {
          throw Exception('Unable to load report.');
        }
        return data;
      }
      final options = await load({'usernames': <String>[]});
      final users = (options['users'] as List).map((u) => u.toString()).toList();
      if (!mounted) return;
      bool allUsers = onlyUser == null;
      DateTime? day;
      String? grade;
      final selected = <String>{if (onlyUser != null) onlyUser};
      String dateText(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final accepted = await showDialog<bool>(context: context, builder: (ctx) =>
        StatefulBuilder(builder: (ctx, update) => AlertDialog(
          title: Text(asPdf ? 'Export PDF report' : 'Export CSV report'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Users'),
              SwitchListTile(title: const Text('All users with predictions'), value: allUsers,
                onChanged: onlyUser != null ? null : (v) => update(() => allUsers = v)),
              if (onlyUser != null) Text(onlyUser),
              if (!allUsers && onlyUser == null) ...[
                TextButton(onPressed: () => update(() { selected.addAll(users); }), child: const Text('Select all')),
                for (final u in users) CheckboxListTile(title: Text(u), value: selected.contains(u),
                  onChanged: (v) => update(() { if (v == true) { selected.add(u); } else { selected.remove(u); } })),
              ],
              const Divider(),
              const Text('Date (Philippine time)'),
              ListTile(title: Text(day == null ? 'All Time' : dateText(day!)), trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final today = DateTime.now().toUtc().add(const Duration(hours: 8));
                  final picked = await showDatePicker(context: ctx, initialDate: day ?? DateTime(today.year,today.month,today.day),
                    firstDate: DateTime(2000), lastDate: DateTime(today.year,today.month,today.day));
                  if (picked != null && ctx.mounted) update(() => day = picked);
                }),
              TextButton(onPressed: () => update(() => day = null), child: const Text('All Time')),
              DropdownButton<String>(isExpanded: true, value: grade ?? 'all', items: const [
                DropdownMenuItem(value: 'all', child: Text('All Grades')),
                DropdownMenuItem(value: 'A+', child: Text('A+ Fresh')),
                DropdownMenuItem(value: 'B+', child: Text('B+ Neutral')),
                DropdownMenuItem(value: 'C+', child: Text('C+ Rotten')),
              ], onChanged: (v) => update(() => grade = v == 'all' ? null : v)),
            ]))),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: allUsers || selected.isNotEmpty ? () => Navigator.pop(ctx, true) : null, child: const Text('Export'))],
        )));
      if (accepted != true || !mounted) return;
      final data = await load({'usernames': onlyUser != null ? [onlyUser] : allUsers ? null : selected.toList(), 'day': day == null ? null : dateText(day!), 'grade': grade});
      final rows = (data['records'] as List).cast<Map>();
      if (rows.isEmpty) { if (mounted) _showToast('No predictions match your selection.'); return; }
      final exportedAt = DateTime.now();
      final records = <_ScanRecord>[];
      final names = <String, String>{};
      final counts = <String, Map<String, int>>{};
      for (final r in rows) {
        final user = r['username'].toString();
        final g = (r['grade'] ?? 'Unknown').toString();
        final c = (r['confidence'] as num?)?.toDouble();
        records.add(_ScanRecord(user, g, c == null || !c.isFinite ? null : (c <= 1 ? c * 100 : c).round().clamp(0,100).toInt(), r['created_at'].toString(), id: (r['id'] as num).toInt()));
        names[user] = (r['full_name'] ?? '').toString();
        final tally = counts.putIfAbsent(user, () => <String,int>{});
        tally[g] = (tally[g] ?? 0) + 1;
      }
      final total = records.length;
      final summary = <List<Object?>>[
        ['Scope', allUsers ? 'All users' : 'Selected users'],
        ['Date (PHT)', day == null ? 'All Time' : dateText(day!)],
        ['Grade filter', grade ?? 'All Grades'],
        ['Total apple predictions', total],
        ['Users with Predictions', counts.length],
        for (final g in ['A+', 'B+', 'C+']) [g, records.where((r) => r.grade == g).length, '${(records.where((r) => r.grade == g).length * 100 / total).toStringAsFixed(1)}%'],
      ];
      final Uint8List bytes;
      if (asPdf) {
        final document = pw.Document(title: 'Fresh Grade AI - Apple Quality Report');
        pw.Widget heading(String title) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 16, bottom: 8),
          child: pw.Text(title, style: pw.TextStyle(fontSize: 14,
            fontWeight: pw.FontWeight.bold, color: PdfColors.green900)));
        pw.Widget table(List<String> headers, List<List<String>> rows) =>
          pw.TableHelper.fromTextArray(headers: headers, data: rows,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.green900),
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.all(6),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.4));
        document.addPage(pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          maxPages: records.length + counts.length + 100,
          header: (_) => pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 12),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.green900))),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('FRESH GRADE AI', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
              pw.Text('Apple Quality Analytics Report | Administrative use', style: const pw.TextStyle(fontSize: 10)),
            ])),
          footer: (ctx) => pw.Align(alignment: pw.Alignment.centerRight,
            child: pw.Text('Fresh Grade AI | Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))),
          build: (_) => [
            heading('01 / Executive summary'),
            table(['Metric', 'Value'], summary.take(5).map((r) => r.map((v) => '$v').toList()).toList()),
            heading('02 / Quality grade distribution'),
            table(['Grade', 'Apples', 'Share'], summary.skip(5).map((r) => r.map((v) => '$v').toList()).toList()),
            heading('03 / Per-user summary'),
            table(['Username', 'Full name', 'Total', 'Fresh', 'Neutral', 'Rotten'], [for (final e in counts.entries) [e.key, names[e.key] ?? '', '${e.value.values.fold<int>(0, (a,b) => a+b)}', '${e.value['A+'] ?? 0}', '${e.value['B+'] ?? 0}', '${e.value['C+'] ?? 0}']]),
            heading('04 / All matching prediction records ($total)'),
            pw.Text('One record represents one apple. Timestamps are Philippine time. Confidence is not model accuracy.', style: const pw.TextStyle(fontSize: 9)),
            table(['ID', 'Username', 'Full name', 'Grade', 'Quality', 'Confidence (%)', 'Timestamp (PHT)'], [for (final r in records) ['${r.id ?? ''}', r.user, names[r.user] ?? '', r.grade, _gradeLabel(r.grade), '${r.confidence ?? ''}', r.date]]),
          ],
        ));
        bytes = await document.save();
      } else {
        // A rectangular dataset: one header, one row per prediction.
        final csv = StringBuffer('\uFEFF');
        void writeRow(List<Object?> row) {
          csv.write(row.map(_csvField).join(','));
          csv.write('\r\n');
        }
        writeRow(['Prediction ID', 'Username', 'Full name', 'Grade', 'Quality', 'Confidence (%)', 'Timestamp (PHT)']);
        for (final r in records) {
          writeRow([r.id, r.user, names[r.user], r.grade, _gradeLabel(r.grade), r.confidence, r.date]);
        }
        bytes = Uint8List.fromList(utf8.encode(csv.toString()));
      }

      if (!mounted) return;
      final extension = asPdf ? 'pdf' : 'csv';
      final mime = asPdf ? MimeType.pdf : MimeType.csv;
      final name = 'fresh-grade-ai-${asPdf ? 'analytics' : 'predictions'}-${exportedAt.millisecondsSinceEpoch}';
      final saver = FileSaver.instance;
      if (kIsWeb) {
        await saver.saveFile(
          name: name,
          bytes: bytes,
          fileExtension: extension,
          mimeType: mime,
        );
        if (mounted) _showToast('Download started: $name.$extension');
      } else {
        final path = await saver.saveAs(
          name: name,
          bytes: bytes,
          fileExtension: extension,
          mimeType: mime,
        );
        if (mounted && path != null && path.isNotEmpty) {
          _showToast('Saved $name.$extension');
        }
      }
    } catch (_) {
      if (mounted) _showToast('Unable to export the report. Please try again.');
    } finally {
      _exportingReport = false;
    }
  }

  String _csvField(Object? value) {
    var text = value?.toString() ?? '';
    if (value is String && !const ['A+', 'B+', 'C+'].contains(text) &&
        (RegExp(r'^\s*[=+@\-＝＋＠－]').hasMatch(text) ||
            text.startsWith('\t') ||
            text.startsWith('\r') ||
            text.startsWith('\n'))) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomePage()),
      (_) => false,
    );
  }

  // --------------------------------------------------------------------------
  // FLOATING CARD DECORATION
  // --------------------------------------------------------------------------
  Widget _floatingCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(22),
    Color? backgroundColor,
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? _surfaceWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderLight, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 24,
            spreadRadius: 0,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }

  // --------------------------------------------------------------------------
  // ANALYTICS & REPORTS PAGE
  // --------------------------------------------------------------------------
  Widget _buildAnalyticsSuite() {
    if (_loadingAnalytics) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: _brandEmerald),
              SizedBox(height: 16),
              Text('Loading analytics from PostgreSQL...', style: TextStyle(color: _slateMuted)),
            ],
          ),
        ),
      );
    }

    if (_analyticsError != null) {
      return _floatingCard(
        backgroundColor: _errorSurface,
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded, size: 40, color: _cullCoral),
            const SizedBox(height: 12),
            Text('Analytics Error: $_analyticsError', style: const TextStyle(color: _cullCoral, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _primaryForest, foregroundColor: Colors.white),
              onPressed: _refreshAllData,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry Sync'),
            ),
          ],
        ),
      );
    }

    final total = _totalDetections;
    final aCount = _gradeCounts['A+'] ?? 0;
    final bCount = _gradeCounts['B+'] ?? 0;
    final cCount = _gradeCounts['C+'] ?? 0;

    final aPct = total > 0 ? (aCount / total * 100).toStringAsFixed(1) : '0.0';
    final bPct = total > 0 ? (bCount / total * 100).toStringAsFixed(1) : '0.0';
    final cPct = total > 0 ? (cCount / total * 100).toStringAsFixed(1) : '0.0';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Breadcrumb and Action Control
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.hub_outlined, size: 14, color: _brandEmerald),
                      SizedBox(width: 6),
                      Text(
                        'APPLE QUALITY ANALYTICS • DATABASE SNAPSHOT',
                        style: TextStyle(
                          color: _brandEmerald,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Apple Quality Analytics',
                    style: TextStyle(
                      color: _slateDark,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'All-time saved apple predictions ($total records). Refresh to retrieve the latest data.',
                    style: TextStyle(color: _slateMuted, fontSize: 13.5),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Granularity Range Pills
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: _raisedSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      _timeframePill('Latest Day'),
                      _timeframePill('Last 7 Days'),
                      
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    // Daily / Weekly Toggle
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: _raisedSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          _velocityModeToggle('Daily'),
                          _velocityModeToggle('Weekly'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _slateDark,
                        side: BorderSide(color: _borderLight),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _exportCSVReport,
                      icon: const Icon(Icons.table_chart_outlined, size: 16),
                      label: const Text('Recent CSV', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _primaryForest,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _exportPDFSummary,
                      icon: const Icon(Icons.file_download_outlined, size: 16),
                      label: const Text('Download PDF', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 24),

        // TOP 4 FLOATING KPI CARDS
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = (constraints.maxWidth - 48) / 4;
            return Row(
              children: [
                SizedBox(
                  width: cardWidth,
                  child: _buildKpiCard(
                    title: 'GRADE A+ (FRESH)',
                    value: '$aCount',
                    badge: '$aPct%',
                    badgeBg: _greenBadge,
                    badgeFg: _greenBadgeText,
                    subtitle1: 'Fresh Apples',
                    subtitle2: '',
                    colorAccent: _freshGreen,
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: cardWidth,
                  child: _buildKpiCard(
                    title: 'GRADE B+ (NEUTRAL)',
                    value: '$bCount',
                    badge: '$bPct%',
                    badgeBg: _amberBadge,
                    badgeFg: _amberBadgeText,
                    subtitle1: 'Neutral Apples',
                    subtitle2: '',
                    colorAccent: _utilityAmber,
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: cardWidth,
                  child: _buildKpiCard(
                    title: 'GRADE C+ (ROTTEN)',
                    value: '$cCount',
                    badge: '$cPct%',
                    badgeBg: _redBadge,
                    badgeFg: _redBadgeText,
                    subtitle1: 'Rotten Apples',
                    subtitle2: '',
                    colorAccent: _cullCoral,
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: cardWidth,
                  child: _buildTotalTelemetryKpiCard(
                    total: total,
                    scanners: _uniqueScanners,
                  ),
                ),
              ],
            );
          },
        ),

        const SizedBox(height: 24),

        // MAIN FLOATING PREDICTION VELOCITY SPLINE CHART (SAFE CALCULATION)
        _buildFloatingPredictionChart(),

        const SizedBox(height: 24),

        // BOTTOM SPLIT: DONUT DISTRIBUTION & TOP REAL INSPECTION OPERATORS
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: _buildQualityGradeBreakdownDonut()),
            const SizedBox(width: 24),
            Expanded(flex: 5, child: _buildTopOperatorsLeaderboard()),
          ],
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // FLOATING PREDICTION VELOCITY SPLINE GRAPH (SAFE NULL & EMPTY HANDLING)
  // --------------------------------------------------------------------------
  Widget _buildFloatingPredictionChart() {
    final isWeekly = _chartVelocityMode == 'Weekly';

    // Aggregate real daily data if weekly is selected
    final days = _timeframeRange == 'Latest Day' && _dailyData.isNotEmpty
        ? _dailyData.sublist(_dailyData.length - 1) : _dailyData;
    final displayPoints = isWeekly ? _aggregateDailyToWeekly(days) : days;

    // SAFE CALCULATION: Replaced displayPoints.fold to prevent Flutter Web Dart2JS error
    int maxVal = 0;
    if (displayPoints.isNotEmpty) {
      for (final e in displayPoints) {
        if (e is Map) {
          final a = (e['A+'] as num? ?? 0).toInt();
          final b = (e['B+'] as num? ?? 0).toInt();
          final c = (e['C+'] as num? ?? 0).toInt();
          final total = a + b + c;
          if (total > maxVal) {
            maxVal = total;
          }
        }
      }
    }

    final peakVal = math.max(10, maxVal);

    return _floatingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    isWeekly
                        ? 'Weekly Prediction Counts'
                        : 'Daily Prediction Counts',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _slateDark,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _greenBadge,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isWeekly ? 'Weekly Aggregate' : 'Daily totals',
                      style: TextStyle(
                        color: _greenBadgeText,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 4,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _chartLegend('A+ Fresh', _freshGreen),
                  const SizedBox(width: 16),
                  _chartLegend('B+ Neutral', _utilityAmber),
                  const SizedBox(width: 16),
                  _chartLegend('C+ Rotten', _cullCoral),
                  const SizedBox(width: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _skyBadge,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.show_chart_rounded, size: 14, color: _skyBadgeText),
                        const SizedBox(width: 4),
                        Text(
                          'Peak: $maxVal apples / period',
                          style: TextStyle(
                            color: _skyBadgeText,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Date controls apply to this chart only. Other totals are all-time. Hover or tap for counts.',
            style: TextStyle(color: _slateMuted, fontSize: 13),
          ),
          const SizedBox(height: 24),

          // Custom Spline Canvas
          SizedBox(
            height: 240,
            child: displayPoints.isEmpty
                ? Center(
                    child: Text(
                      'No predictions were recorded for the selected period.',
                      style: TextStyle(color: _slateMuted),
                    ),
                  )
                : _InteractivePredictionChart(
                    key: ValueKey(isWeekly),
                    data: List.of(displayPoints),
                    maxPeak: peakVal,
                    isWeekly: isWeekly,
                  ),
          ),

          const SizedBox(height: 14),
          Divider(color: _borderLight, height: 1),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: _freshGreen, size: 8),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Database: PostgreSQL  •  Model Pipeline: YOLO + MobileNetV2  •  Endpoint: /auth/admin/analytics',
                      style: TextStyle(color: _slateMuted, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              Text(
                _lastSyncTime != null
                    ? 'SYNCED ${_formatDateText(_lastSyncTime!.toIso8601String())} • POSTGRESQL SNAPSHOT'
                    : 'CONNECTING...',
                style: TextStyle(
                  color: _slateMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _aggregateDailyToWeekly(List<Map<String, dynamic>> daily) {
    if (daily.isEmpty) return [];
    final List<Map<String, dynamic>> weeks = [];
    int weekNum = 1;
    for (int i = 0; i < daily.length; i += 7) {
      final chunk = daily.skip(i).take(7).toList();
      int a = 0, b = 0, c = 0;
      for (final day in chunk) {
        a += (day['A+'] as num? ?? 0).toInt();
        b += (day['B+'] as num? ?? 0).toInt();
        c += (day['C+'] as num? ?? 0).toInt();
      }
      final first = chunk.first['date'];
      final last = chunk.last['date'];
      weeks.add({
        'date': 'Week $weekNum',
        'date_range': first == last ? '$first' : '$first – $last',
        'A+': a,
        'B+': b,
        'C+': c,
      });
      weekNum++;
    }
    return weeks;
  }

  // --------------------------------------------------------------------------
  // DONUT GRADE BREAKDOWN & STATS (SAFE NULL & ZERO HANDLING)
  // --------------------------------------------------------------------------
  Widget _buildQualityGradeBreakdownDonut() {
    final aCount = _gradeCounts['A+'] ?? 0;
    final bCount = _gradeCounts['B+'] ?? 0;
    final cCount = _gradeCounts['C+'] ?? 0;
    final total = _totalDetections > 0 ? _totalDetections : (aCount + bCount + cCount);

    final aPct = total > 0 ? (aCount / total * 100).toStringAsFixed(1) : '0';
    final bPct = total > 0 ? (bCount / total * 100).toStringAsFixed(1) : '0';
    final cPct = total > 0 ? (cCount / total * 100).toStringAsFixed(1) : '0';

    return _floatingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Apple Quality Grade Breakdown',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _slateDark,
                ),
              ),
              Icon(Icons.more_vert, color: _slateMuted, size: 20),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Actual distribution of all saved predictions grouped by quality grade.',
            style: TextStyle(color: _slateMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              // Donut Canvas (animated)
              SizedBox(
                width: 150,
                height: 150,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('$aCount-$bCount-$cCount'),
                  tween: Tween<double>(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1000),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => CustomPaint(
                    painter: _GradeDonutPainter(
                      values: [aCount.toDouble(), bCount.toDouble(), cCount.toDouble()],
                      colors: [_freshGreen, _utilityAmber, _cullCoral],
                      trackColor: _raisedSurface,
                      progress: t,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$total',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: _slateDark,
                            ),
                          ),
                          Text(
                            'SCANNED',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _slateMuted,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              // Detail blocks
              Expanded(
                child: Column(
                  children: [
                    _donutDetailTile(
                      color: _freshGreen,
                      title: 'Fresh (A+)',
                      pct: '$aPct%',
                      crates: '$aCount units',
                      specs: 'Visually fresh',
                    ),
                    const SizedBox(height: 10),
                    _donutDetailTile(
                      color: _utilityAmber,
                      title: 'Neutral (B+)',
                      pct: '$bPct%',
                      crates: '$bCount units',
                      specs: 'Visible bruises or scabs',
                    ),
                    const SizedBox(height: 10),
                    _donutDetailTile(
                      color: _cullCoral,
                      title: 'Rotten (C+)',
                      pct: '$cPct%',
                      crates: '$cCount units',
                      specs: 'Visible decay',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(color: _borderLight, height: 1),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Unique Inspectors: $_uniqueScanners recorded users',
                style: TextStyle(color: _slateMuted, fontSize: 12),
              ),
              InkWell(
                onTap: _exportCSVReport,
                child: Row(
                  children: [
                    Text(
                      'Export prediction records',
                      style: TextStyle(
                        color: _forestInk,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 14, color: _forestInk),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // TOP REAL INSPECTION OPERATORS (FASTAPI: `top_users`)
  // --------------------------------------------------------------------------
  Widget _buildTopOperatorsLeaderboard() {
    return _floatingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Top Apple Scanners',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _slateDark,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _greenBadge,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_topOperators.length} ranked users',
                  style: TextStyle(
                    color: _greenBadgeText,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Operators ranked by count of saved apple predictions stored in PostgreSQL.',
            style: TextStyle(color: _slateMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 16),
          if (_topOperators.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('No operator scans have been recorded yet.', style: TextStyle(color: _slateMuted)),
              ),
            )
          else
            for (var i = 0; i < math.min(_topOperators.length, 4); i++) ...[
              () {
                final op = _topOperators[i];
                final username = (op['username'] ?? 'User').toString();
                final detections = (op['detections'] as num?)?.toInt() ?? 0;
                final initials = username.isNotEmpty ? username.substring(0, math.min(2, username.length)).toUpperCase() : 'OP';

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _bgLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _borderLight.withOpacity(0.6)),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '#${i + 1}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _slateDark,
                        ),
                      ),
                      const SizedBox(width: 12),
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: _borderLight,
                        child: Text(
                          initials,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _forestInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              username,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: _slateDark,
                              ),
                            ),
                            Text(
                              'Recorded scanner',
                              style: TextStyle(color: _slateMuted.withOpacity(0.9), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _greenBadge,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$detections apples',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _greenBadgeText,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }(),
            ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$_uniqueScanners total unique user scanners recorded',
                style: TextStyle(color: _slateMuted, fontSize: 12),
              ),
              InkWell(
                onTap: () => setState(() => _selectedNav = 1),
                child: Row(
                  children: [
                    Text(
                      'Manage Users Table',
                      style: TextStyle(
                        color: _forestInk,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 16, color: _forestInk),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // USERS MANAGEMENT TAB (FASTAPI: GET /auth/users & PATCH /status)
  // --------------------------------------------------------------------------
  Widget _buildUsersPage() {
    final filtered = _users.where((u) {
      final matchesSearch = '${u.name} ${u.username} ${u.email}'
          .toLowerCase()
          .contains(_searchFilter.toLowerCase());
      final matchesStatus = _userStatusFilter == 'All' ||
          (_userStatusFilter == 'Active' ? u.active : !u.active);
      return matchesSearch && matchesStatus;
    }).toList();

    return _floatingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PostgreSQL User Accounts Governance',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _slateDark),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Direct account status control via PATCH /auth/users/{id}/status (${_users.length} total accounts).',
                    style: TextStyle(color: _slateMuted, fontSize: 12.5),
                  ),
                ],
              ),
              IconButton(
                tooltip: 'Refresh users',
                onPressed: _fetchRegisteredUsers,
                icon: Icon(Icons.refresh_rounded, color: _forestInk),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Search & Filter Bar
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    onChanged: (v) => setState(() => _searchFilter = v),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded, size: 18, color: _slateMuted),
                      hintText: 'Search by name, username, or email...',
                      hintStyle: TextStyle(fontSize: 12.5, color: _slateMuted),
                      filled: true,
                      fillColor: _bgLight,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _borderLight)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _borderLight)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _userStatusFilter,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'All', child: Text('All Accounts')),
                  DropdownMenuItem(value: 'Active', child: Text('Active Only')),
                  DropdownMenuItem(value: 'Inactive', child: Text('Inactive Only')),
                ],
                onChanged: (v) => setState(() => _userStatusFilter = v ?? 'All'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loadingUsers)
            const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator(color: _brandEmerald)))
          else if (filtered.isEmpty)
            Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('No matching users found.', style: TextStyle(color: _slateMuted))))
          else
            for (var i = 0; i < filtered.length; i++) ...[
              if (i > 0) Divider(height: 1, color: _borderLight),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: _borderLight,
                      child: Text(
                        filtered[i].name.isNotEmpty ? filtered[i].name[0].toUpperCase() : '?',
                        style: TextStyle(fontWeight: FontWeight.bold, color: _forestInk),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(filtered[i].name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _slateDark)),
                              if (filtered[i].role == 'admin') ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: _amberBadge, borderRadius: BorderRadius.circular(4)),
                                  child: Text('Admin', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: _amberBadgeText)),
                                ),
                              ],
                            ],
                          ),
                          Text('@${filtered[i].username} • ${filtered[i].email}', style: TextStyle(fontSize: 11.5, color: _slateMuted)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: filtered[i].active ? _greenBadge : _redBadge,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        filtered[i].active ? 'Active' : 'Inactive',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: filtered[i].active ? _greenBadgeText : _redBadgeText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: 'View user details',
                      icon: const Icon(Icons.visibility_outlined),
                      onPressed: () => _viewUserDetails(filtered[i]),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: filtered[i].active ? _cullCoral : _freshGreen,
                        side: BorderSide(color: filtered[i].active ? _cullCoral.withOpacity(0.5) : _freshGreen.withOpacity(0.5)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: filtered[i].role == 'admin' ? null : () => _toggleUserActiveStatus(filtered[i]),
                      child: Text(filtered[i].role == 'admin' ? 'Protected' : filtered[i].active ? 'Deactivate' : 'Activate', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // SCAN RECORDS TAB (FASTAPI: `user_summaries` from /auth/admin/analytics)
  // --------------------------------------------------------------------------
  Widget _buildScanRecordsPage() {
    int count(Map<String, dynamic> row, String key) => (row[key] as num?)?.toInt() ?? 0;
    final filtered = _userSummaries.where((r) {
      final matchesSearch = (r['username'] ?? '').toString().toLowerCase().contains(_searchFilter.trim().toLowerCase());
      return matchesSearch && (_scanGradeFilter == 'All' || count(r, _scanGradeFilter) > 0);
    }).toList();

    return _floatingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('User Prediction Records', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _slateDark)),
                  const SizedBox(height: 4),
                  Text('All-time summaries • ${_userSummaries.length} users with predictions.', style: TextStyle(color: _slateMuted, fontSize: 12.5)),
                ],
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _primaryForest, foregroundColor: Colors.white),
                onPressed: _exportCSVReport,
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Export Records CSV'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Filter Bar
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    onChanged: (v) => setState(() => _searchFilter = v),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded, size: 18, color: _slateMuted),
                      hintText: 'Search username...',
                      hintStyle: TextStyle(fontSize: 12.5, color: _slateMuted),
                      filled: true,
                      fillColor: _bgLight,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _borderLight)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _borderLight)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _scanGradeFilter,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'All', child: Text('All Grades')),
                  DropdownMenuItem(value: 'A+', child: Text('Grade A+ Fresh')),
                  DropdownMenuItem(value: 'B+', child: Text('Grade B+ Neutral')),
                  DropdownMenuItem(value: 'C+', child: Text('Grade C+ Rotten')),
                ],
                onChanged: (v) => setState(() => _scanGradeFilter = v ?? 'All'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loadingAnalytics)
            const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator(color: _brandEmerald)))
          else if (_analyticsError != null)
            TextButton(onPressed: _fetchAnalyticsTelemetry, child: const Text('Unable to load records. Retry'))
          else if (filtered.isEmpty)
            Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('No matching predictions found.', style: TextStyle(color: _slateMuted))))
          else
            for (final entry in filtered)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(border: Border.all(color: _borderLight), borderRadius: BorderRadius.circular(12)),
                child: ExpansionTile(
                  key: PageStorageKey<String>('scan-user-${entry['username']}'),
                  title: Text('${entry['username']}', style: TextStyle(fontWeight: FontWeight.bold, color: _slateDark)),
                  subtitle: Text('${count(entry, 'total')} total predictions', style: TextStyle(color: _slateMuted)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Wrap(spacing: 12, runSpacing: 8, children: [
                      for (final grade in ['A+', 'B+', 'C+'])
                        Chip(label: Text('$grade ${_gradeLabel(grade)}: ${count(entry, grade)} (${(count(entry, 'total') == 0 ? 0.0 : count(entry, grade) * 100 / count(entry, 'total')).toStringAsFixed(1)}%)', style: TextStyle(color: _gradeColor(grade)))),
                    ]),
                    if (count(entry, 'total') > count(entry, 'A+') + count(entry, 'B+') + count(entry, 'C+'))
                      Text('Other grades: ${count(entry, 'total') - count(entry, 'A+') - count(entry, 'B+') - count(entry, 'C+')}'),
                    Wrap(spacing: 8, children: [
                      TextButton(onPressed: () => _exportReport(asPdf: false, onlyUser: entry['username'].toString()), child: const Text('Export CSV')),
                      TextButton(onPressed: () => _exportReport(asPdf: true, onlyUser: entry['username'].toString()), child: const Text('Export PDF')),
                    ]),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // SETTINGS & APPEARANCE TAB
  // --------------------------------------------------------------------------
  Widget _buildSettingsPage() {
    return _floatingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('System & Administrator Preferences', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _slateDark)),
          const SizedBox(height: 4),
          Text('Live API and authentication connection settings.', style: TextStyle(color: _slateMuted, fontSize: 12.5)),
          const SizedBox(height: 20),
          ListTile(
            leading: const Icon(Icons.api_rounded, color: _brandEmerald),
            title: const Text('FastAPI Endpoint Base URL', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(ApiService.baseUrl),
          ),
          Divider(height: 1, color: _borderLight),
          ListTile(
            leading: Icon(Icons.palette_outlined, color: _forestInk),
            title: const Text('Theme Appearance', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(_isDark ? 'Dark mode is on' : 'Light mode is on'),
            trailing: IconButton(onPressed: _toggleTheme, icon: const Icon(Icons.brightness_6_outlined)),
          ),
          Divider(height: 1, color: _borderLight),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: _cullCoral),
            title: const Text('Admin Logout', style: TextStyle(fontWeight: FontWeight.w700, color: _cullCoral)),
            subtitle: const Text('Safely terminate your active JWT session'),
            onTap: _logout,
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // HELPER TILES & PILLS
  // --------------------------------------------------------------------------
  Widget _timeframePill(String title) {
    final active = _timeframeRange == title;
    return GestureDetector(
      onTap: () => setState(() => _timeframeRange = title),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? _surfaceWhite : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: active
              ? [const BoxShadow(color: Color(0x10000000), blurRadius: 4, offset: Offset(0, 1))]
              : null,
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? _slateDark : _slateMuted,
          ),
        ),
      ),
    );
  }

  Widget _velocityModeToggle(String mode) {
    final active = _chartVelocityMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _chartVelocityMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? _primaryForest : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          mode,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? Colors.white : _slateMuted,
          ),
        ),
      ),
    );
  }

  Widget _donutDetailTile({
    required Color color,
    required String title,
    required String pct,
    required String crates,
    required String specs,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _bgLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _borderLight.withOpacity(0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 4),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: _slateDark)),
                    Text(pct, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: color)),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(specs, style: TextStyle(color: _slateMuted, fontSize: 11)),
                    Text(crates, style: TextStyle(color: _slateMuted, fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String badge,
    required Color badgeBg,
    required Color badgeFg,
    required String subtitle1,
    required String subtitle2,
    required Color colorAccent,
  }) {
    return _floatingCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _slateMuted, letterSpacing: 0.4),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                child: Text(badge, style: TextStyle(color: badgeFg, fontSize: 10, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: _slateDark, letterSpacing: -1),
              ),
              const SizedBox(width: 6),
              Text('apples', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _slateMuted)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.trending_up_rounded, size: 14, color: colorAccent),
              const SizedBox(width: 4),
              Text(subtitle1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colorAccent)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: _raisedSurface, borderRadius: BorderRadius.circular(4)),
                child: Text(subtitle2, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _slateMuted)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTotalTelemetryKpiCard({required int total, required int scanners}) {
    return _floatingCard(
      backgroundColor: const Color(0xFF032D23),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                'TOTAL REAL TELEMETRY',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF6EE7B7), letterSpacing: 0.5),
              ),
              Icon(Icons.sensors_rounded, size: 16, color: Color(0xFF6EE7B7)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$total',
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -1),
              ),
              const SizedBox(width: 6),
              const Text('apples', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white70)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.people_outline_rounded, size: 14, color: Color(0xFF34D399)),
              const SizedBox(width: 4),
              Text(
                '$scanners active inspectors',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF34D399)),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFF064E3B), borderRadius: BorderRadius.circular(4)),
                child: const Text('POSTGRESQL', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF6EE7B7))),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chartLegend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _slateDark)),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // TOPBAR & CHROME
  // --------------------------------------------------------------------------
  Widget _buildTopAppBar() {
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: _surfaceWhite,
        border: Border(bottom: BorderSide(color: _borderLight)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 42,
              child: TextField(
                onChanged: (v) => setState(() => _searchFilter = v),
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded, size: 20, color: _slateMuted),
                  hintText: 'Filter batch, specimen grade, operator username, or barcode...',
                  hintStyle: TextStyle(fontSize: 13, color: _slateMuted),
                  filled: true,
                  fillColor: _bgLight,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _borderLight)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _borderLight)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _raisedSurface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(Icons.circle, size: 7, color: _brandEmerald),
                SizedBox(width: 6),
                Text('FastAPI Connected', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _slateDark)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Refresh telemetry',
            onPressed: _refreshAllData,
            icon: Icon(Icons.refresh_rounded, color: _slateDark),
          ),
          const SizedBox(width: 8),
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: _primaryForest,
                child: Icon(Icons.person, color: Colors.white, size: 18),
              ),
              SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Administrator', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _slateDark)),
                  Text('System Superuser', style: TextStyle(fontSize: 11, color: _slateMuted)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // PERSISTENT SIDEBAR
  // --------------------------------------------------------------------------
  Widget _buildLeftSidebar() {
    final expanded = _sidebarExpanded;
    return Container(
      width: expanded ? 250 : 76,
      color: _primaryForest,
      child: Column(
        children: [
          Container(
            height: 70,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: _brandEmerald, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.apple_rounded, color: _primaryForest, size: 22),
                ),
                if (expanded) ...[
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Fresh Grade', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                        Text('AI TELEMETRY HUB', style: TextStyle(color: Color(0xFF6EE7B7), fontSize: 9.5, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                      ],
                    ),
                  ),
                ],
                IconButton(
                  onPressed: () => setState(() => _sidebarExpanded = !_sidebarExpanded),
                  icon: Icon(expanded ? Icons.chevron_left : Icons.chevron_right, color: Colors.white70, size: 18),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              children: [
                for (int i = 0; i < _navSections.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _selectedNav = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: _selectedNav == i ? Colors.white.withOpacity(0.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(_navIcons[i], color: _selectedNav == i ? _brandEmerald : Colors.white70, size: 20),
                            if (expanded) ...[
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  _navSections[i],
                                  style: TextStyle(
                                    color: _selectedNav == i ? Colors.white : Colors.white70,
                                    fontSize: 13,
                                    fontWeight: _selectedNav == i ? FontWeight.bold : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined, color: Colors.white70, size: 20),
            title: expanded ? const Text('Toggle Theme', style: TextStyle(color: Colors.white70, fontSize: 13)) : null,
            onTap: _toggleTheme,
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Color(0xFFFCA5A5), size: 20),
            title: expanded ? const Text('Logout', style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 13)) : null,
            onTap: _logout,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(data: _dashboardTheme, child: _buildDashboard());
  }

  Widget _buildDashboard() {
    return Scaffold(
      backgroundColor: _bgLight,
      body: Row(
        children: [
          _buildLeftSidebar(),
          Expanded(
            child: Column(
              children: [
                _buildTopAppBar(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: switch (_selectedNav) {
                      1 => _buildUsersPage(),
                      2 => _buildScanRecordsPage(),
                      3 => _buildAnalyticsSuite(),
                      4 => _buildSettingsPage(),
                      _ => _buildAnalyticsSuite(),
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// REAL DATA SPLINE CHART (PLOTS ACTUAL POSTGRESQL POINTS) — ENHANCED
// ============================================================================
class _InteractivePredictionChart extends StatefulWidget {
  const _InteractivePredictionChart({
    super.key,
    required this.data,
    required this.maxPeak,
    required this.isWeekly,
  });

  final List<Map<String, dynamic>> data;
  final int maxPeak;
  final bool isWeekly;

  @override
  State<_InteractivePredictionChart> createState() =>
      _InteractivePredictionChartState();
}

class _InteractivePredictionChartState
    extends State<_InteractivePredictionChart>
    with SingleTickerProviderStateMixin {
  int? _selectedIndex;
  late final AnimationController _anim;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _progress = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);
    _anim.forward();
  }

  // Cheap signature so animation only replays when the data really changes
  // (the parent passes a fresh List.of(...) on every rebuild).
  int _signature(List<Map<String, dynamic>> d) {
    int sig = d.length;
    for (final e in d) {
      sig = (sig * 31 +
              (e['A+'] as num? ?? 0).toInt() * 7 +
              (e['B+'] as num? ?? 0).toInt() * 13 +
              (e['C+'] as num? ?? 0).toInt() * 17) &
          0x3FFFFFFF;
    }
    return sig;
  }

  @override
  void didUpdateWidget(covariant _InteractivePredictionChart old) {
    super.didUpdateWidget(old);
    if (_signature(old.data) != _signature(widget.data)) {
      _selectedIndex = null;
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _selectAt(double x, double width) {
    final count = widget.data.length;
    final plotWidth = width -
        _FloatingRealDataSplinePainter.leftPadding -
        _FloatingRealDataSplinePainter.rightPadding;
    if (count == 0 || plotWidth <= 0) return;

    final fraction =
        (x - _FloatingRealDataSplinePainter.leftPadding) / plotWidth;
    final index = count == 1
        ? 0
        : (fraction * (count - 1)).round().clamp(0, count - 1).toInt();
    if (_selectedIndex != index) setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final index = _selectedIndex;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final point = index != null && index < widget.data.length
        ? widget.data[index]
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width <=
            _FloatingRealDataSplinePainter.leftPadding +
                _FloatingRealDataSplinePainter.rightPadding) {
          return const SizedBox.shrink();
        }
        final tooltipWidth = math.min(230.0, width);
        final markerX = point == null
            ? 0.0
            : _FloatingRealDataSplinePainter.pointX(
                width, index!, widget.data.length);
        final popupX = (markerX + 14 + tooltipWidth <= width
                ? markerX + 14
                : markerX - tooltipWidth - 14)
            .clamp(0.0, width - tooltipWidth)
            .toDouble();

        return MouseRegion(
          cursor: SystemMouseCursors.precise,
          onHover: (event) => _selectAt(event.localPosition.dx, width),
          onExit: (_) {
            if (_selectedIndex != null) setState(() => _selectedIndex = null);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _selectAt(details.localPosition.dx, width),
            onHorizontalDragUpdate: (details) =>
                _selectAt(details.localPosition.dx, width),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedBuilder(
                  animation: _progress,
                  builder: (context, _) => CustomPaint(
                    painter: _FloatingRealDataSplinePainter(
                      data: widget.data,
                      maxPeak: widget.maxPeak,
                      isWeekly: widget.isWeekly,
                      selectedIndex: point == null ? null : index,
                      progress: _progress.value,
                      gridColor: dark
                          ? const Color(0xFF344458)
                          : const Color(0xFFE2E8F0),
                      labelColor: dark
                          ? const Color(0xFFA7B5C8)
                          : const Color(0xFF64748B),
                      markerBorder:
                          dark ? const Color(0xFF182332) : Colors.white,
                    ),
                  ),
                ),
                if (point != null)
                  Positioned(
                    top: 8,
                    left: popupX,
                    width: tooltipWidth,
                    child: IgnorePointer(child: _tooltip(point)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tooltip(Map<String, dynamic> point) {
    final fresh = (point['A+'] as num? ?? 0).toInt();
    final utility = (point['B+'] as num? ?? 0).toInt();
    final rotten = (point['C+'] as num? ?? 0).toInt();
    final total = fresh + utility + rotten;
    final label = (point['date_range'] ?? point['date'] ?? '').toString();

    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: DefaultTextStyle(
        style: TextStyle(color: scheme.onSurface, fontSize: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 12.5)),
            const SizedBox(height: 8),
            _gradeRow(_freshGreen, 'A+ Fresh', fresh, total),
            _gradeRow(_utilityAmber, 'B+ Neutral', utility, total),
            _gradeRow(_cullCoral, 'C+ Rotten', rotten, total),
            const SizedBox(height: 4),
            Divider(height: 10, color: scheme.outlineVariant),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total predictions',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                Text('$total',
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 13)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _gradeRow(Color color, String label, int count, int total) {
    final share = total > 0 ? count / total : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(label)),
              Text('$count',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              SizedBox(
                width: 38,
                child: Text(
                  '${(share * 100).toStringAsFixed(0)}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      fontSize: 10.5,
                      color: color,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 3,
              color: color,
              backgroundColor: color.withOpacity(0.15),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingRealDataSplinePainter extends CustomPainter {
  final List<Map<String, dynamic>> data;
  final int maxPeak;
  final bool isWeekly;
  final int? selectedIndex;
  final double progress;
  final Color gridColor, labelColor, markerBorder;

  static const leftPadding = 35.0;
  static const rightPadding = 20.0;

  static double pointX(double width, int index, int count) {
    final graphWidth = width - leftPadding - rightPadding;
    return leftPadding +
        (count > 1 ? graphWidth * index / (count - 1) : graphWidth / 2);
  }

  _FloatingRealDataSplinePainter({
    required this.data,
    required this.maxPeak,
    required this.isWeekly,
    this.selectedIndex,
    this.progress = 1.0,
    required this.gridColor,
    required this.labelColor,
    required this.markerBorder,
  });

  void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 4.0, gap = 4.0;
    double x = a.dx;
    while (x < b.dx) {
      final end = math.min(x + dash, b.dx);
      canvas.drawLine(Offset(x, a.dy), Offset(end, a.dy), paint);
      x += dash + gap;
    }
  }

  // Smooth curve (Catmull-Rom -> Bezier) with vertical clamping so the
  // line never overshoots below zero or above neighbouring points.
  Path _smoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    final n = pts.length;
    for (int i = 0; i < n - 1; i++) {
      final p0 = pts[i == 0 ? 0 : i - 1];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = pts[i + 2 < n ? i + 2 : n - 1];

      final lo = math.min(p1.dy, p2.dy);
      final hi = math.max(p1.dy, p2.dy);

      final c1x = p1.dx + (p2.dx - p0.dx) / 6;
      final c1y = (p1.dy + (p2.dy - p0.dy) / 6).clamp(lo, hi).toDouble();
      final c2x = p2.dx - (p3.dx - p1.dx) / 6;
      final c2y = (p2.dy - (p3.dy - p1.dy) / 6).clamp(lo, hi).toDouble();

      path.cubicTo(c1x, c1y, c2x, c2y, p2.dx, p2.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const bottomPadding = 30.0;
    const topPadding = 20.0;
    final graphWidth = size.width - leftPadding - rightPadding;
    final graphHeight = size.height - topPadding - bottomPadding;
    final baseY = topPadding + graphHeight;

    final safePeak = maxPeak <= 0 ? 10 : maxPeak;
    final tickStep = math.max(1, (safePeak / 4).ceil());
    final niceMax = tickStep * 4;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    // ---- Grid + Y labels (integer ticks, dashed) ----
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final basePaint = Paint()
      ..color = gridColor.withOpacity(0.9)
      ..strokeWidth = 1.4;

    for (int step = 0; step <= 4; step++) {
      final yVal = tickStep * step;
      final yPos = baseY - (step * (graphHeight / 4));
      if (step == 0) {
        canvas.drawLine(Offset(leftPadding, yPos),
            Offset(size.width - rightPadding, yPos), basePaint);
      } else {
        _dashedLine(canvas, Offset(leftPadding, yPos),
            Offset(size.width - rightPadding, yPos), gridPaint);
      }
      textPainter.text = TextSpan(
        text: '$yVal',
        style: TextStyle(
            color: labelColor, fontSize: 10, fontWeight: FontWeight.w600),
      );
      textPainter.layout();
      textPainter.paint(
          canvas, Offset(leftPadding - 8 - textPainter.width, yPos - 6));
    }

    if (data.isEmpty) return;

    // ---- Selected guide line ----
    final highlight = selectedIndex;
    if (highlight != null && highlight < data.length) {
      final x = pointX(size.width, highlight, data.length);
      final guideRect = Rect.fromLTWH(x - 14, topPadding, 28, graphHeight);
      canvas.drawRect(
        guideRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              labelColor.withOpacity(0.0),
              labelColor.withOpacity(0.10),
              labelColor.withOpacity(0.0),
            ],
          ).createShader(guideRect),
      );
      canvas.drawLine(
        Offset(x, topPadding),
        Offset(x, baseY),
        Paint()
          ..color = labelColor.withOpacity(0.55)
          ..strokeWidth = 1,
      );
    }

    List<Offset> pointsFor(String key) {
      final pts = <Offset>[];
      for (int i = 0; i < data.length; i++) {
        final val = (data[i][key] as num? ?? 0).toDouble();
        final x = pointX(size.width, i, data.length);
        final y = baseY - ((val / niceMax) * graphHeight);
        pts.add(Offset(x, y));
      }
      return pts;
    }

    final showDots = data.length <= 14;

    void drawCurve(String key, Color color, double fillOpacity) {
      final pts = pointsFor(key);
      if (pts.isEmpty) return;

      if (pts.length >= 2) {
        final path = _smoothPath(pts);

        // Area fill
        final fillPath = Path.from(path)
          ..lineTo(pts.last.dx, baseY)
          ..lineTo(pts.first.dx, baseY)
          ..close();
        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withOpacity(fillOpacity),
                color.withOpacity(0.0),
              ],
            ).createShader(
                Rect.fromLTWH(leftPadding, topPadding, graphWidth, graphHeight)),
        );

        // Soft glow
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withOpacity(0.28)
            ..strokeWidth = 7
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );

        // Main line
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = 2.8
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }

      if (showDots || pts.length == 1) {
        final ring = Paint()
          ..color = markerBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        final dot = Paint()..color = color;
        for (final pt in pts) {
          canvas.drawCircle(pt, 3.6, dot);
          canvas.drawCircle(pt, 3.6, ring);
        }
      }
    }

    // ---- Animated reveal (left -> right) ----
    canvas.save();
    final revealW = progress >= 1.0
        ? size.width
        : leftPadding + graphWidth * progress + 6;
    canvas.clipRect(Rect.fromLTWH(0, 0, revealW, size.height));
    drawCurve('C+', _cullCoral, 0.10);
    drawCurve('B+', _utilityAmber, 0.12);
    drawCurve('A+', _freshGreen, 0.24);
    canvas.restore();

    // ---- Selected markers with halo ----
    if (highlight != null && highlight < data.length) {
      final x = pointX(size.width, highlight, data.length);
      void marker(String key, Color color) {
        final val = (data[highlight][key] as num? ?? 0).toDouble();
        final y = baseY - ((val / niceMax) * graphHeight);
        canvas.drawCircle(Offset(x, y), 10, Paint()..color = color.withOpacity(0.18));
        canvas.drawCircle(Offset(x, y), 5.5, Paint()..color = color);
        canvas.drawCircle(
          Offset(x, y),
          5.5,
          Paint()
            ..color = markerBorder
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
      }

      marker('C+', _cullCoral);
      marker('B+', _utilityAmber);
      marker('A+', _freshGreen);
    }

    // ---- X-axis labels (thinned out when crowded) ----
    final labelEvery = data.length > 10 ? (data.length / 7).ceil() : 1;
    for (int i = 0; i < data.length; i++) {
      final isSelected = highlight == i;
      if (!isSelected && i % labelEvery != 0 && i != data.length - 1) continue;

      final dateRaw = (data[i]['date'] ?? '').toString();
      String label = dateRaw;
      if (!isWeekly) {
        final parts = dateRaw.split('-');
        label = parts.length >= 3 ? '${parts[1]}/${parts[2]}' : dateRaw;
      }
      textPainter.text = TextSpan(
        text: label,
        style: TextStyle(
          color: isSelected ? _freshGreen : labelColor,
          fontSize: 10.5,
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(pointX(size.width, i, data.length) - (textPainter.width / 2),
            size.height - bottomPadding + 10),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FloatingRealDataSplinePainter old) =>
      old.data != data ||
      old.maxPeak != maxPeak ||
      old.isWeekly != isWeekly ||
      old.selectedIndex != selectedIndex ||
      old.progress != progress ||
      old.gridColor != gridColor ||
      old.labelColor != labelColor ||
      old.markerBorder != markerBorder;
}

// ============================================================================
// DONUT RING PAINTER (SAFE TOTAL CALCULATION) — ENHANCED
// ============================================================================
class _GradeDonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  final Color trackColor;
  final double progress;

  const _GradeDonutPainter({
    required this.values,
    required this.colors,
    required this.trackColor,
    this.progress = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 18.0;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);

    double total = 0.0;
    int nonZero = 0;
    for (final v in values) {
      total += v;
      if (v > 0) nonZero++;
    }

    // Track
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = trackColor,
    );

    if (total <= 0) return;

    final gap = nonZero > 1 ? 0.28 : 0.0;
    double start = -math.pi / 2;

    for (int i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * 2 * math.pi * progress;
      final arc = math.max(0.0, sweep - gap);
      if (arc > 0) {
        final startAngle = start + gap / 2;

        // soft glow
        canvas.drawArc(
          rect,
          startAngle,
          arc,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke + 4
            ..strokeCap = StrokeCap.round
            ..color = colors[i].withOpacity(0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );

        canvas.drawArc(
          rect,
          startAngle,
          arc,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = nonZero > 1 ? StrokeCap.round : StrokeCap.butt
            ..color = colors[i],
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _GradeDonutPainter old) =>
      old.values != values ||
      old.colors != colors ||
      old.trackColor != trackColor ||
      old.progress != progress;
}
