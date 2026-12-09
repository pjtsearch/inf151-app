import 'package:flutter/material.dart';

import '../models/child.dart';
import '../models/goal.dart';
import '../models/reminder_settings.dart';
import '../services/goal_reminder_service.dart';
import '../widgets/child_id_qr_code.dart';
import '../widgets/reminder_settings_editor.dart';

class ChildSettingsPage extends StatefulWidget {
  const ChildSettingsPage({
    super.key,
    required this.reminderService,
    required this.goals,
    required this.child,
    required this.onSignOut,
  });

  final GoalReminderService reminderService;
  final List<Goal> goals;
  final Child child;
  final Future<void> Function() onSignOut;

  @override
  State<ChildSettingsPage> createState() => _ChildSettingsPageState();
}

class _ChildSettingsPageState extends State<ChildSettingsPage> {
  ReminderSettings? _settings;
  bool _loading = true;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final settings = await widget.reminderService.loadSettings();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _save(ReminderSettings settings) async {
    setState(() {
      _settings = settings;
      _saving = true;
    });
    try {
      await widget.reminderService.saveSettings(settings);
      await widget.reminderService.sync(widget.goals, [widget.child]);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save reminder settings. Please try again.')),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    await widget.onSignOut();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showQrCode() {
    final childId = widget.child.id;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('My QR code')),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Parents can scan this QR code to add you',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ChildIdQrCode(childId: childId, size: 280),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const contentPadding = EdgeInsets.symmetric(horizontal: 24);
    final headingStyle = Theme.of(context).textTheme.headlineSmall;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 24),
          children: [
            Padding(
              padding: contentPadding,
              child: Text('Parents', style: headingStyle),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: contentPadding,
              leading: const Icon(Icons.qr_code_2),
              title: const Text('Add parent'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _showQrCode,
            ),
            const SizedBox(height: 24),
            Padding(
              padding: contentPadding,
              child: Text('Reminders', style: headingStyle),
            ),
            const SizedBox(height: 20),
            if (_settings case final settings?)
              ReminderSettingsEditor(
                value: settings,
                service: widget.reminderService,
                enabled: !_loading && !_saving,
                onChanged: _save,
                contentPadding: contentPadding,
              )
            else if (_failed)
              Padding(
                padding: contentPadding,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _load,
                    child: const Text('Could not load reminders. Try again.'),
                  ),
                ),
              )
            else
              const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 32),
            const Padding(padding: contentPadding, child: Divider()),
            const SizedBox(height: 16),
            Padding(
              padding: contentPadding,
              child: OutlinedButton.icon(
                onPressed: _saving ? null : _signOut,
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
