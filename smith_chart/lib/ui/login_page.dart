import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/config/app_environment.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/ui/glass_panel.dart';
import 'package:smith_chart/utils/auth_error_helper.dart';

class LoginPage extends StatefulWidget {
  final bool isLogin;
  const LoginPage({this.isLogin = true, super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {

  Future<void> _resetPassword(String email) async {
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter your email address first.")));
      return;
    }
    try {
      await Provider.of<AuthState>(context, listen: false).sendPasswordResetRequest(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Password reset email sent (or request logged)."), backgroundColor: Colors.green));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: ${e.toString().split(']').last.trim()}"), backgroundColor: Colors.redAccent));
    }
  }

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController(); // For faculty
  final TextEditingController _passwordController = TextEditingController(); // For faculty
  
  final TextEditingController _studentEmailController = TextEditingController();
  final TextEditingController _studentPasswordController = TextEditingController();

  bool _isFacultyLogin = false;
  bool _isStudentSignUp = false;
  bool _isLoading = false;
  bool _obscureFacultyPassword = true;
  bool _obscureStudentPassword = true;

  @override
  void initState() {
    super.initState();
    _isStudentSignUp = !widget.isLogin;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0F172A)],
          ),
        ),
        child: Stack(
          children: [
            // Background glow
            Positioned(
              top: -100,
              right: -100,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF6200EE).withValues(alpha: 0.2),
                ),
              ),
            ),
            Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Builder(
                    builder: (context) {
                      final isSmallPhone = MediaQuery.of(context).size.width < 360;
                      return Padding(
                        padding: EdgeInsets.all(isSmallPhone ? 16.0 : 32.0),
                        child: GlassPanel(
                          child: Padding(
                            padding: EdgeInsets.all(isSmallPhone ? 24.0 : 40.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.radar,
                              size: 64,
                              color: Color(0xFF00FF88),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              "SMITH CHART.IO",
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 2,
                                  ),
                            ),
                            const Text(
                              "Academic Research & Training Portal",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: (AppEnvConfig.isLocal || Firebase.apps.isEmpty)
                                    ? const Color(0xFF0EA5E9).withValues(alpha: 0.14)
                                    : const Color(0xFF10B981).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: (AppEnvConfig.isLocal || Firebase.apps.isEmpty)
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                                      : const Color(0xFF34D399).withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    (AppEnvConfig.isLocal || Firebase.apps.isEmpty)
                                        ? Icons.offline_bolt
                                        : Icons.cloud_done_outlined,
                                    color: (AppEnvConfig.isLocal || Firebase.apps.isEmpty)
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF34D399),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      (AppEnvConfig.isLocal || Firebase.apps.isEmpty)
                                          ? 'Offline Local Mode: Sign in enters your on-device Student/Faculty workspace instantly (saved locally).'
                                          : 'Online Firebase Auth & Firestore Active — or use Guest Mode below anytime offline.',
                                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 28),
                            if (_isFacultyLogin) ...[
                              TextField(
                                controller: _usernameController,
                                style: const TextStyle(color: Colors.white),
                                decoration: InputDecoration(
                                  labelText: "Faculty Email",
                                  labelStyle: const TextStyle(color: Colors.white70),
                                  prefixIcon: const Icon(Icons.person_outline, color: Colors.white70),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Colors.white24),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF6200EE)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              TextField(
                                controller: _passwordController,
                                obscureText: _obscureFacultyPassword,
                                style: const TextStyle(color: Colors.white),
                                decoration: InputDecoration(
                                  labelText: "Password",
                                  labelStyle: const TextStyle(color: Colors.white70),
                                  prefixIcon: const Icon(Icons.lock_outline, color: Colors.white70),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Colors.white24),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF6200EE)),
                                  ),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscureFacultyPassword ? Icons.visibility_off : Icons.visibility,
                                      color: Colors.white70,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _obscureFacultyPassword = !_obscureFacultyPassword;
                                      });
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                        padding: const EdgeInsets.symmetric(vertical: 16),
                                        side: const BorderSide(color: Colors.white24),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _isFacultyLogin = false;
                                          _usernameController.clear();
                                          _passwordController.clear();
                                        });
                                      },
                                      child: const Text("BACK", style: TextStyle(color: Colors.white)),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                        backgroundColor: const Color(0xFF6200EE),
                                        padding: const EdgeInsets.symmetric(vertical: 16),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                      onPressed: _isLoading ? null : () async {
                                        final user = _usernameController.text.trim();
                                        final pass = _passwordController.text.trim();
                                        
                                        if (user.isEmpty || !user.contains('@')) {
                                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter a valid email address.")));
                                          return;
                                        }
                                        if (pass.length < 6) {
                                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Password must be at least 6 characters.")));
                                          return;
                                        }

                                        setState(() => _isLoading = true);
                                        try {
                                          final auth = Provider.of<AuthState>(context, listen: false);
                                          if (AppEnvConfig.isLocal || Firebase.apps.isEmpty) {
                                            await auth.loginLocalDemoFaculty(user, allowOfflineFallback: true);
                                          } else {
                                            await auth.loginFaculty(user, pass);
                                          }
                                        } catch (e) {
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text("Login Failed: ${AuthErrorHelper.getMessage(e)}"), backgroundColor: Colors.redAccent),
                                          );
                                        } finally {
                                          if (mounted) setState(() => _isLoading = false);
                                        }
                                      },
                                      child: _isLoading 
                                          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                          : const Text("LOGIN", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () => _resetPassword(_usernameController.text.trim()),
                                child: const Text("Forgot Password?", style: TextStyle(color: Colors.white54)),
                              ),
                            ] else ...[
                              // STUDENT FLOW
                              if (_isStudentSignUp) ...[
                                TextField(
                                  controller: _nameController,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: InputDecoration(
                                    labelText: "Full Name",
                                    labelStyle: const TextStyle(color: Colors.white70),
                                    prefixIcon: const Icon(Icons.badge, color: Colors.white70),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Colors.white24),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFF00FF88)),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              TextField(
                                controller: _studentEmailController,
                                style: const TextStyle(color: Colors.white),
                                decoration: InputDecoration(
                                  labelText: "Student Email",
                                  labelStyle: const TextStyle(color: Colors.white70),
                                  prefixIcon: const Icon(Icons.email, color: Colors.white70),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Colors.white24),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF00FF88)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              TextField(
                                controller: _studentPasswordController,
                                obscureText: _obscureStudentPassword,
                                style: const TextStyle(color: Colors.white),
                                decoration: InputDecoration(
                                  labelText: "Password",
                                  labelStyle: const TextStyle(color: Colors.white70),
                                  prefixIcon: const Icon(Icons.lock, color: Colors.white70),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Colors.white24),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF00FF88)),
                                  ),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscureStudentPassword ? Icons.visibility_off : Icons.visibility,
                                      color: Colors.white70,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _obscureStudentPassword = !_obscureStudentPassword;
                                      });
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                                ElevatedButton(
                                  onPressed: _isLoading ? null : () async {
                                    final email = _studentEmailController.text.trim();
                                    final password = _studentPasswordController.text.trim();
                                    final name = _nameController.text.trim();
                                    
                                    if (email.isEmpty || !email.contains('@')) {
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter a valid email address")));
                                      return;
                                    }
                                    if (password.length < 6) {
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Password must be at least 6 characters")));
                                      return;
                                    }
                                    if (_isStudentSignUp && name.isEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Name is required for sign up")));
                                      return;
                                    }

                                    setState(() => _isLoading = true);
                                    try {
                                      final auth = Provider.of<AuthState>(context, listen: false);
                                      final displayName = name.isEmpty ? email.split('@')[0] : name;
                                      if (AppEnvConfig.isLocal || Firebase.apps.isEmpty) {
                                        await auth.loginLocalDemoStudent(email, displayName, allowOfflineFallback: true);
                                      } else {
                                        await auth.loginStudent(
                                          email,
                                          password,
                                          displayName,
                                          isSignUp: _isStudentSignUp,
                                        );
                                      }
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text("Error: ${AuthErrorHelper.getMessage(e)}"), backgroundColor: Colors.redAccent),
                                      );
                                    } finally {
                                      if (mounted) setState(() => _isLoading = false);
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF00FF88),
                                    foregroundColor: Colors.black,
                                    minimumSize: const Size.fromHeight(56),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: _isLoading
                                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                                      : Text(_isStudentSignUp ? "CREATE ACCOUNT" : "LOGIN", style: const TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              const SizedBox(height: 12),
                              if (!_isStudentSignUp)
                                TextButton(
                                  onPressed: () => _resetPassword(_studentEmailController.text.trim()),
                                  child: const Text("Forgot Password?", style: TextStyle(color: Colors.white54)),
                                ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _isStudentSignUp = !_isStudentSignUp;
                                  });
                                },
                                child: Text(
                                  _isStudentSignUp ? "Already have an account? Login" : "Need an account? Sign Up",
                                  style: const TextStyle(color: Color(0xFF00FF88)),
                                ),
                              ),
                              const Divider(color: Colors.white24, height: 32),
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _isFacultyLogin = true;
                                  });
                                },
                                icon: const Icon(Icons.person_pin_circle, color: Color(0xFF6200EE)),
                                label: const Text("Faculty Login", style: TextStyle(color: Colors.white70)),
                              ),
                              const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: _isLoading ? null : () async {
                                    setState(() => _isLoading = true);
                                    try {
                                      await Provider.of<AuthState>(context, listen: false).loginGuest();
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text("Guest Login Failed: ${AuthErrorHelper.getMessage(e)}"), backgroundColor: Colors.redAccent),
                                      );
                                    } finally {
                                      if (mounted) setState(() => _isLoading = false);
                                    }
                                  },
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Colors.white24),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.rocket_launch, color: Colors.white70),
                                label: const Text("Try it now as Guest", style: TextStyle(color: Colors.white70)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }
              ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
