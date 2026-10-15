import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'login.dart';
import 'services/api_service.dart';
import 'services/server_settings.dart';

/// Signed-in screen. Holds the fruit-prediction overview, the profile form
/// (where the user lives + organisation) and the table of what was saved.
class DashboardPage extends StatefulWidget {
  final String username;
  final String? email;
  final int? userId;

  const DashboardPage({
    super.key,
    required this.username,
    this.email,
    this.userId,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final fullNameController = TextEditingController();
  final purokController = TextEditingController();
  final barangayController = TextEditingController();
  final cityController = TextEditingController();
  final provinceController = TextEditingController();
  final orgController = TextEditingController();

  bool loadingProfile = true;
  bool saving = false;
  Map<String, dynamic>? profile;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    fullNameController.dispose();
    purokController.dispose();
    barangayController.dispose();
    cityController.dispose();
    provinceController.dispose();
    orgController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadProfile() async {
    if (widget.userId == null) {
      setState(() => loadingProfile = false);
      return;
    }

    final data = await ApiService.getProfile(widget.userId!);
    if (!mounted) return;

    final saved = data['profile'];

    setState(() {
      loadingProfile = false;
      if (saved is Map) {
        profile = Map<String, dynamic>.from(saved);
        fullNameController.text = (saved['full_name'] ?? '').toString();
        purokController.text = (saved['purok'] ?? '').toString();
        barangayController.text = (saved['barangay'] ?? '').toString();
        cityController.text = (saved['city'] ?? '').toString();
        provinceController.text = (saved['province'] ?? '').toString();
        orgController.text = (saved['organization'] ?? '').toString();
      }
    });
  }

  Future<void> _saveProfile() async {
    if (widget.userId == null) {
      showMessage('Please log in again to save your profile.');
      return;
    }

    final fullName = fullNameController.text.trim();
    final purok = purokController.text.trim();
    final barangay = barangayController.text.trim();
    final city = cityController.text.trim();
    final province = provinceController.text.trim();

    if (fullName.isEmpty ||
        purok.isEmpty ||
        barangay.isEmpty ||
        city.isEmpty ||
        province.isEmpty) {
      showMessage('Please fill in all required fields.');
      return;
    }

    setState(() => saving = true);

    final data = await ApiService.saveProfile(
      userId: widget.userId!,
      fullName: fullName,
      purok: purok,
      barangay: barangay,
      city: city,
      province: province,
      organization: orgController.text.trim(),
    );

    if (!mounted) return;
    setState(() => saving = false);

    showMessage((data['message'] ?? 'Something went wrong.').toString());

    if (data['status'] == 'success') {
      await _loadProfile();
    }
  }

  void _logout() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial =
        widget.username.isEmpty ? 'U' : widget.username[0].toUpperCase();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Dashboard',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.green,
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Server address',
            onPressed: () => showServerSettings(context),
            icon: const Icon(Icons.dns_rounded),
          ),
          IconButton(
            tooltip: 'Log out',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: loadingProfile
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _WelcomeCard(username: widget.username, email: widget.email),
                const SizedBox(height: 16),
                const _StatsCard(),
                const SizedBox(height: 16),
                _ProfileForm(
                  fullName: fullNameController,
                  purok: purokController,
                  barangay: barangayController,
                  city: cityController,
                  province: provinceController,
                  organization: orgController,
                  saving: saving,
                  onSubmit: _saveProfile,
                ),
                const SizedBox(height: 16),
                _SavedTable(profile: profile),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Welcome banner
// ---------------------------------------------------------------------------

class _WelcomeCard extends StatelessWidget {
  final String username;
  final String? email;

  const _WelcomeCard({required this.username, this.email});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.greenDark, AppColors.green],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.psychology,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, $username!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                    (email == null || email!.isEmpty)
                        ? 'Your fruit prediction overview'
                        : email!,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stats
// ---------------------------------------------------------------------------

class _Stat {
  final String label;
  final String value;
  final String note;
  final IconData icon;
  final bool highlighted;

  const _Stat(
    this.label,
    this.value,
    this.note,
    this.icon, {
    this.highlighted = false,
  });
}

class _StatsCard extends StatelessWidget {
  const _StatsCard();

  static const stats = [
    _Stat(
      'Predictions',
      '128',
      'All time',
      Icons.insights_rounded,
      highlighted: true,
    ),
    _Stat('Fresh', '86', '67% of total', Icons.eco_rounded),
    _Stat('Ripe', '31', '24% of total', Icons.water_drop_rounded),
    _Stat('Rejected', '11', '9% of total', Icons.block_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.55,
      children: [for (final s in stats) _StatTile(s)],
    );
  }
}

class _StatTile extends StatelessWidget {
  final _Stat stat;

  const _StatTile(this.stat);

  @override
  Widget build(BuildContext context) {
    final fg = stat.highlighted ? Colors.white : AppColors.text;
    final sub = stat.highlighted ? const Color(0xCCFFFFFF) : AppColors.muted;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: stat.highlighted ? AppColors.green : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: stat.highlighted ? AppColors.green : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  stat.label,
                  style: TextStyle(color: sub, fontWeight: FontWeight.w600),
                ),
              ),
              Icon(stat.icon, size: 18, color: sub),
            ],
          ),
          const Spacer(),
          Text(
            stat.value,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: fg,
              height: 1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            stat.note,
            style: TextStyle(color: sub, fontSize: 12),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Profile form
// ---------------------------------------------------------------------------

class _ProfileForm extends StatelessWidget {
  final TextEditingController fullName;
  final TextEditingController purok;
  final TextEditingController barangay;
  final TextEditingController city;
  final TextEditingController province;
  final TextEditingController organization;
  final bool saving;
  final VoidCallback onSubmit;

  const _ProfileForm({
    required this.fullName,
    required this.purok,
    required this.barangay,
    required this.city,
    required this.province,
    required this.organization,
    required this.saving,
    required this.onSubmit,
  });

  Widget _field(
    TextEditingController controller, {
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your information',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tell us where you are based. Fields marked * are required.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 18),
          _field(
            fullName,
            label: 'Full name *',
            icon: Icons.person_outline_rounded,
            hint: 'Juan Dela Cruz',
          ),
          _field(
            purok,
            label: 'Purok *',
            icon: Icons.location_on_outlined,
            hint: 'Purok 3',
          ),
          _field(
            barangay,
            label: 'Barangay *',
            icon: Icons.home_outlined,
            hint: 'Barangay Mabini',
          ),
          _field(
            city,
            label: 'City / Municipality *',
            icon: Icons.apartment_outlined,
            hint: 'Davao City',
          ),
          _field(
            province,
            label: 'Province *',
            icon: Icons.map_outlined,
            hint: 'Davao del Sur',
          ),
          _field(
            organization,
            label: 'Organization (optional)',
            icon: Icons.groups_outlined,
            hint: 'Farmer cooperative, school club, etc.',
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: saving ? null : onSubmit,
              child: saving
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'SAVE INFORMATION',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Saved table
// ---------------------------------------------------------------------------

class _SavedTable extends StatelessWidget {
  final Map<String, dynamic>? profile;

  const _SavedTable({this.profile});

  Widget _row(String label, String value, {bool odd = false}) {
    return Container(
      color: odd ? const Color(0xFFFAFBF9) : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Saved record',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  p == null
                      ? 'Nothing saved yet — fill in the form above.'
                      : 'Last updated: ${p['updated_at'] ?? '—'}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (p == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No record yet.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            )
          else ...[
            _row('Full name', (p['full_name'] ?? '').toString()),
            _row(
              'Purok',
              (p['purok'] ?? '').toString(),
              odd: true,
            ),
            _row('Barangay', (p['barangay'] ?? '').toString()),
            _row('City', (p['city'] ?? '').toString(), odd: true),
            _row('Province', (p['province'] ?? '').toString()),
            _row(
              'Organization',
              (p['organization'] ?? '').toString(),
              odd: true,
            ),
          ],
        ],
      ),
    );
  }
}
