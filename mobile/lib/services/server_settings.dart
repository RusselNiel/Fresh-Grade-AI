import 'package:flutter/material.dart';

import '../app_theme.dart';
import 'api_service.dart';
import 'server_locator.dart';

/// Lets the user see, type in, or auto-scan for the backend address.
Future<void> showServerSettings(BuildContext context) {
  return showDialog(
    context: context,
    builder: (_) => const _ServerSettingsDialog(),
  );
}

class _ServerSettingsDialog extends StatefulWidget {
  const _ServerSettingsDialog();

  @override
  State<_ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<_ServerSettingsDialog> {
  late final TextEditingController address;

  /// checking -> ok | fail
  String status = 'checking';
  bool busy = false;
  String progress = '';

  @override
  void initState() {
    super.initState();
    address = TextEditingController(text: ApiService.baseUrl);
    _check();
  }

  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  void flash(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _check() async {
    setState(() => status = 'checking');

    // [resolve] also tries port 8000 when the address has no port typed.
    final hit = await ServerLocator.resolve(ApiService.baseUrl);

    if (!mounted) return;
    setState(() => status = hit != null ? 'ok' : 'fail');
  }

  Future<void> _save() async {
    final url = ServerLocator.normalise(address.text);

    if (url.isEmpty) {
      flash('Please enter a server address.');
      return;
    }

    setState(() {
      busy = true;
      progress = 'Checking $url …';
    });

    // "192.168.1.25" also tries "192.168.1.25:8000" - the port uvicorn picks
    // when the backend was started without start-backend.bat.
    final hit = await ServerLocator.resolve(url);

    if (!mounted) return;
    setState(() {
      busy = false;
      progress = '';
      status = hit != null ? 'ok' : 'fail';
    });

    if (hit == null) {
      flash('Cannot reach $url - is the server running?');
      return;
    }

    await ApiService.setBaseUrl(hit);
    if (!mounted) return;

    flash('Server set to $hit');
    Navigator.pop(context);
  }

  Future<void> _autoDetect() async {
    setState(() {
      busy = true;
      progress = 'Scanning this network…';
    });

    final found = await ServerLocator.discover(
      priority: [
        address.text.trim(),
        kApiBaseUrl,
        ...kFallbackServerCandidates,
      ],
      onProgress: (checked, total) {
        if (mounted) {
          setState(() => progress = 'Scanning… $checked / $total');
        }
      },
    );

    if (!mounted) return;
    setState(() {
      busy = false;
      progress = '';
    });

    if (found == null) {
      flash('No server found. Is it running on the same WiFi?');
      return;
    }

    await ApiService.setBaseUrl(found);
    if (!mounted) return;

    setState(() {
      address.text = found;
      status = 'ok';
    });

    flash('Found $found');
    Navigator.pop(context);
  }

  Widget _statusChip() {
    late final Color color;
    late final String label;
    late final IconData icon;

    switch (status) {
      case 'ok':
        color = AppColors.green;
        label = 'Connected';
        icon = Icons.check_circle_rounded;
        break;
      case 'fail':
        color = AppColors.danger;
        label = 'Not reachable';
        icon = Icons.error_rounded;
        break;
      default:
        color = AppColors.amber;
        label = 'Checking…';
        icon = Icons.pending_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.greenLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.dns_rounded,
                    color: AppColors.greenDark,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Server address',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ),
                _statusChip(),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'The phone and the laptop must be on the same WiFi (or '
              'hotspot). The app normally finds the server by itself - type '
              'the laptop IP (e.g. 192.168.1.25) only if it does not. '
              'Ports 80 and 8000 are both tried automatically.',
              style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.45),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: address,
              keyboardType: TextInputType.url,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: '192.168.1.25',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            if (progress.isNotEmpty) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                minHeight: 6,
                borderRadius: BorderRadius.circular(999),
                color: AppColors.green,
                backgroundColor: AppColors.greenLight,
              ),
              const SizedBox(height: 8),
              Text(
                progress,
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : _autoDetect,
                    icon: const Icon(Icons.search_rounded, size: 18),
                    label: const Text('Scan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: busy ? null : _save,
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
