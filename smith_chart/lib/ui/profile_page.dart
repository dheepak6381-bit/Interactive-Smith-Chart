import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/ui/glass_panel.dart';
import 'package:smith_chart/ui/avatar_helper.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late TextEditingController _nameController;
  late TextEditingController _passwordController;
  int _selectedAvatarId = 0;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthState>(context, listen: false);
    _nameController = TextEditingController(text: auth.userName ?? '');
    _passwordController = TextEditingController();
    _selectedAvatarId = auth.avatarId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    setState(() => _isLoading = true);
    try {
      final auth = Provider.of<AuthState>(context, listen: false);
      await auth.updateProfile(_nameController.text.trim(), _selectedAvatarId);
      
      if (_passwordController.text.isNotEmpty) {
        await auth.changePassword(_passwordController.text.trim());
        _passwordController.clear();
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Profile updated successfully!"), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to update: ${e.toString().split(']').last.trim()}"), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final circuitState = Provider.of<CircuitState>(context, listen: false);

    return Scaffold(
      backgroundColor: AppTheme.background(context),
      appBar: AppBar(
        title: Text("My Profile", style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary(context))),
        backgroundColor: AppTheme.surface(context),
        iconTheme: IconThemeData(color: AppTheme.textPrimary(context)),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              circuitState.themeMode == ThemeMode.light
                  ? Icons.dark_mode
                  : Icons.light_mode,
              color: AppTheme.textPrimary(context),
            ),
            onPressed: () {
              circuitState.toggleTheme();
              setState(() {});
            },
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left side: Avatar selection
                Expanded(
                  flex: 1,
                  child: GlassPanel(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AvatarHelper.getAvatar(_selectedAvatarId, size: 120),
                          const SizedBox(height: 24),
                          Text("Choose Avatar", style: TextStyle(color: AppTheme.textPrimary(context), fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            alignment: WrapAlignment.center,
                            children: List.generate(AvatarHelper.avatars.length, (index) {
                              final isSelected = _selectedAvatarId == index;
                              return InkWell(
                                onTap: () => setState(() => _selectedAvatarId = index),
                                borderRadius: BorderRadius.circular(25),
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected ? AppTheme.textPrimary(context) : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: AvatarHelper.getAvatar(index, size: 40),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                // Right side: Form
                Expanded(
                  flex: 2,
                  child: GlassPanel(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Basic Info",
                            style: TextStyle(color: AppTheme.textPrimary(context), fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 24),
                          TextField(
                            controller: _nameController,
                            style: TextStyle(color: AppTheme.textPrimary(context)),
                            decoration: InputDecoration(
                              labelText: "Display Name *",
                              labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                              filled: true,
                              fillColor: AppTheme.textPrimary(context).withValues(alpha: 0.05),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppTheme.success(context))),
                            ),
                          ),
                          const SizedBox(height: 32),
                          Text(
                            "Security",
                            style: TextStyle(color: AppTheme.textPrimary(context), fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 24),
                          TextField(
                            controller: _passwordController,
                            obscureText: true,
                            style: TextStyle(color: AppTheme.textPrimary(context)),
                            decoration: InputDecoration(
                              labelText: "New Password (Optional)",
                              labelStyle: TextStyle(color: AppTheme.textSecondary(context)),
                              filled: true,
                              fillColor: AppTheme.textPrimary(context).withValues(alpha: 0.05),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppTheme.success(context))),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "Leave password blank if you don't want to change it. Note: You must have logged in recently to change your password.",
                            style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
                          ),
                          const SizedBox(height: 32),
                          Text(
                            "Preferences",
                            style: TextStyle(color: AppTheme.textPrimary(context), fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 12),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            activeTrackColor: AppTheme.success(context).withValues(alpha: 0.5),
                            activeThumbColor: AppTheme.success(context),
                            title: Text(
                              "Haptic/Sound Feedback on Match",
                              style: TextStyle(color: AppTheme.textPrimary(context)),
                            ),
                            subtitle: Text(
                              "Play a success pulse when a load is matched.",
                              style: TextStyle(color: AppTheme.textSecondary(context), fontSize: 12),
                            ),
                            value: circuitState.playFeedbackSound,
                            onChanged: (bool value) {
                              circuitState.setPlayFeedbackSound(value);
                            },
                          ),
                          const SizedBox(height: 40),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _saveProfile,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.success(context),
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 20),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              child: _isLoading 
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                                  : const Text("SAVE CHANGES", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
