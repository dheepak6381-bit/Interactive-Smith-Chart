import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/config/app_environment.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/utils/offline_readiness.dart';

class LandingPage extends StatefulWidget {
  final VoidCallback onStartEngineering;
  final VoidCallback onStartExam;
  final VoidCallback onStartTutorials;
  final VoidCallback onViewHistory;

  // Extended workspace entry callbacks
  final VoidCallback? onStartMatchingStudio;
  final VoidCallback? onStartVirtualLab;
  final VoidCallback? onStartVnaAnalyzer;
  final VoidCallback? onStartLearningCenter;
  final VoidCallback? onStartFormulaExplorer;
  final VoidCallback? onStartTutor;
  final VoidCallback? onStartMicrostrip;
  final VoidCallback? onStartTolerance;
  final VoidCallback? onStartPresenter;
  final VoidCallback? onOpenStudentWorkspace;
  final VoidCallback? onOpenFacultyWorkspace;
  final VoidCallback? onSignIn;

  const LandingPage({
    required this.onStartEngineering,
    required this.onStartExam,
    required this.onStartTutorials,
    required this.onViewHistory,
    this.onStartMatchingStudio,
    this.onStartVirtualLab,
    this.onStartVnaAnalyzer,
    this.onStartLearningCenter,
    this.onStartFormulaExplorer,
    this.onStartTutor,
    this.onStartMicrostrip,
    this.onStartTolerance,
    this.onStartPresenter,
    this.onOpenStudentWorkspace,
    this.onOpenFacultyWorkspace,
    this.onSignIn,
    super.key,
  });

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  double _previewR = 75.0;
  double _previewX = 50.0;
  final double _previewZ0 = 50.0;
  OfflineReadinessStatus _offlineStatus = const OfflineReadinessStatus(
    isReadyOffline: false,
    label: 'Checking offline cache...',
  );

  @override
  void initState() {
    super.initState();
    _checkOfflineReadiness();
  }

  Future<void> _checkOfflineReadiness() async {
    final st = await OfflineReadinessProbe.check();
    if (mounted) {
      setState(() => _offlineStatus = st);
    }
  }

  AuthState? _maybeAuth(BuildContext context) {
    try {
      return Provider.of<AuthState>(context);
    } catch (_) {
      return null;
    }
  }

  CircuitState? _maybeCircuit(BuildContext context) {
    try {
      return Provider.of<CircuitState>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  void _applyPreviewAndOpenStudio() {
    final circuit = _maybeCircuit(context);
    if (circuit != null) {
      circuit.updateZo(_previewZ0);
      circuit.updateLoad(_previewR, _previewX);
    }
    widget.onStartEngineering();
  }

  void _openDocsDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.menu_book_outlined),
            SizedBox(width: 8),
            Expanded(child: Text('Documentation & Scientific Conventions')),
          ],
        ),
        content: const SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '1. RF Mathematical Conventions',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  '• Reflection coefficient: Γ = (Z − Z0) / (Z + Z0) for real positive Z0.\n'
                  '• Normalized impedance & admittance: z = Z / Z0, y = 1 / z = Y · Z0.\n'
                  '• Passive VSWR: (1 + |Γ|) / (1 − |Γ|); Return Loss = −20 log10(|Γ|).\n'
                  '• Guided wavelength: λ_g = (c · VF) / f.\n'
                  '• Singularities (open, short, matched) preserve explicit ∞ / Undefined states instead of NaN or 999 placeholders.',
                ),
                SizedBox(height: 12),
                Text(
                  '2. Studio Keyboard Shortcuts',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  '• Ctrl+Z / Ctrl+Y: Undo / Redo circuit edits\n'
                  '• Arrow Keys: Fine-tune load resistance & reactance\n'
                  '• Scroll Wheel / Drag: Interactive Smith Chart inspection',
                ),
                SizedBox(height: 12),
                Text(
                  '3. Guest Access vs Institutional Accounts',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  '• Guests have unrestricted access to Smith Chart Studio, Matching Studio, Virtual RF Lab, Learning Center, VNA Analyzer, and Calculators.\n'
                  '• Student & Faculty accounts enable classroom enrollment, assignment submission, rubric evaluation, and synchronized gradebooks.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = _maybeAuth(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = AppTheme.primary(context);

    final zImp = ImpedanceValue.fromComplex(Complex(_previewR, _previewX));
    final gamma = ReflectionCalculator.impedanceToGamma(zImp, _previewZ0);
    final refl = ReflectionCalculator.fromGamma(gamma);
    final power = PowerCalculator.fromGamma(gamma);

    return Scaffold(
      backgroundColor: AppTheme.background(context),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isDesktop = width >= 980;
            final isCompact = width < 640;

            return Column(
              children: [
                _buildTopNav(context, auth, isDesktop, isCompact),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 16 : (isDesktop ? 36 : 24),
                      vertical: 20,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1240),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeroSection(
                              context,
                              isDesktop: isDesktop,
                              primary: primary,
                              isDark: isDark,
                              gamma: gamma,
                              refl: refl,
                              power: power,
                            ),
                            const SizedBox(height: 28),
                            _buildSectionTitle(
                              context,
                              'Learning & Virtual Laboratory',
                              'Structured RF curriculum, guided interactive Smith Chart exercises, bilingual analytical tutoring, and 15 simulation experiments.',
                            ),
                            const SizedBox(height: 12),
                            _buildModuleGrid(
                              context,
                              width: width,
                              cards: [
                                _ModuleCardData(
                                  title: 'Learn by Doing Center',
                                  subtitle:
                                      '10 structured modules, interactive Plot-the-Load & Predict-Movement challenges.',
                                  icon: Icons.school_outlined,
                                  accent: primary,
                                  onTap: widget.onStartLearningCenter ??
                                      widget.onStartTutorials,
                                ),
                                _ModuleCardData(
                                  title: 'Virtual RF Laboratory',
                                  subtitle:
                                      '15 experiments with guided/independent modes, immutable snapshots, and PDF lab records.',
                                  icon: Icons.science_outlined,
                                  accent: const Color(0xFF059669),
                                  onTap: widget.onStartVirtualLab ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'RF Formula Explorer',
                                  subtitle:
                                      'Derivations, symbols, units, and live calculators for one-port, microstrip, and S-parameters.',
                                  icon: Icons.functions,
                                  accent: AppTheme.accentBlue(context),
                                  onTap: widget.onStartFormulaExplorer ??
                                      widget.onStartTutorials,
                                ),
                                _ModuleCardData(
                                  title: 'Bilingual Analytical Tutor',
                                  subtitle:
                                      'Deterministic step-by-step explanations in English, தமிழ், and Tanglish (Beginner to Viva modes).',
                                  icon: Icons.translate,
                                  accent: const Color(0xFF7C3AED),
                                  onTap: widget.onStartTutor ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Worked Textbooks & Examples',
                                  subtitle:
                                      'Load classic Pozar and academic impedance matching examples straight onto the chart.',
                                  icon: Icons.menu_book_outlined,
                                  accent: AppTheme.warning(context),
                                  onTap: widget.onStartTutorials,
                                ),
                                _ModuleCardData(
                                  title: 'Practice & Assessments',
                                  subtitle:
                                      'Timed diagnostic RF concept quizzes and numerical problem checks.',
                                  icon: Icons.quiz_outlined,
                                  accent: const Color(0xFF0284C7),
                                  onTap: widget.onStartExam,
                                ),
                              ],
                            ),
                            const SizedBox(height: 28),
                            _buildSectionTitle(
                              context,
                              'RF Engineering & Measurement Suite',
                              'High-precision pure Dart simulation tools sharing one unified RF numerical engine.',
                            ),
                            const SizedBox(height: 12),
                            _buildModuleGrid(
                              context,
                              width: width,
                              cards: [
                                _ModuleCardData(
                                  title: 'Smith Chart Studio',
                                  subtitle:
                                      'Interactive Z/Y charts, lumped & distributed ladder networks, frequency sweeps, PNG/PDF/JSON exports.',
                                  icon: Icons.radar,
                                  accent: primary,
                                  onTap: widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Matching Network Studio',
                                  subtitle:
                                      'Automated L-section, Single/Double Stub, Quarter-Wave, Pi & T networks with step playback.',
                                  icon: Icons.auto_fix_high,
                                  accent: AppTheme.warning(context),
                                  onTap: widget.onStartMatchingStudio ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'VNA & S1P/S2P Analyzer',
                                  subtitle:
                                      'Touchstone .s1p/.s2p import, Z/Y/ABCD matrix conversion, return/insertion loss plots, CSV export.',
                                  icon: Icons.show_chart,
                                  accent: AppTheme.accentBlue(context),
                                  onTap: widget.onStartVnaAnalyzer ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Monte Carlo Tolerance',
                                  subtitle:
                                      'Evaluate passband yield across seeded component tolerance spreads and mismatch targets.',
                                  icon: Icons.tune,
                                  accent: const Color(0xFF059669),
                                  onTap: widget.onStartTolerance ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Microstrip Line Calculator',
                                  subtitle:
                                      'Hammerstad-Jensen synthesis and analysis for Z0, effective ε_eff, and physical trace geometry.',
                                  icon: Icons.straighten,
                                  accent: const Color(0xFF0284C7),
                                  onTap: widget.onStartMicrostrip ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Saved Simulation History',
                                  subtitle:
                                      'Review previous designs and exported engineering snapshots stored locally or in your account.',
                                  icon: Icons.history,
                                  accent: AppTheme.textSecondary(context),
                                  onTap: widget.onViewHistory,
                                ),
                              ],
                            ),
                            const SizedBox(height: 28),
                            _buildSectionTitle(
                              context,
                              'Academic Teaching & Classroom Collaboration',
                              'Role-scoped institutional workspaces and lecture hall demonstration tools.',
                            ),
                            const SizedBox(height: 12),
                            _buildModuleGrid(
                              context,
                              width: width,
                              cards: [
                                _ModuleCardData(
                                  title: 'Student Workspace',
                                  subtitle:
                                      'Join courses with invitation codes, launch assigned labs, submit circuits, and read feedback.',
                                  icon: Icons.assignment_ind_outlined,
                                  accent: primary,
                                  onTap: widget.onOpenStudentWorkspace ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Faculty Workspace',
                                  subtitle:
                                      'Manage courses, sections, lab assignments, submission replay, rubric grading, and CSV gradebooks.',
                                  icon: Icons.co_present_outlined,
                                  accent: AppTheme.accentBlue(context),
                                  onTap: widget.onOpenFacultyWorkspace ??
                                      widget.onSignIn ??
                                      widget.onStartEngineering,
                                ),
                                _ModuleCardData(
                                  title: 'Classroom Projector Mode',
                                  subtitle:
                                      'High-contrast full-screen presentation mode with large readouts and hide/reveal walkthroughs.',
                                  icon: Icons.present_to_all,
                                  accent: AppTheme.warning(context),
                                  onTap: widget.onStartPresenter ??
                                      widget.onStartEngineering,
                                ),
                              ],
                            ),
                            const SizedBox(height: 28),
                            _buildScientificTrustPanel(context, width),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopNav(
    BuildContext context,
    AuthState? auth,
    bool isDesktop,
    bool isCompact,
  ) {
    final primary = AppTheme.primary(context);
    final isSignedIn = auth != null && auth.isAuthenticated && !auth.isGuest;
    final roleLabel = auth == null || auth.role == UserRole.none || auth.isGuest
        ? 'Guest Mode'
        : '${auth.userName ?? 'User'} (${auth.role.name})';

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 12 : 24,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
        border: Border(
          bottom: BorderSide(color: AppTheme.border(context)),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.radar, color: primary, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isCompact ? 'SMITH CHART.IO' : 'SMITH CHART.IO 3.0',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: isCompact ? 14 : 17,
                        letterSpacing: 0.4,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    if (AppEnvConfig.showBanner)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppEnvConfig.isEmulator
                              ? AppTheme.warning(context)
                              : primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          AppEnvConfig.badgeLabel,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                if (!isCompact)
                  Text(
                    'Akatsuki | RF Excellence • Learn. Simulate. Design. Validate. Teach.',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
              ],
            ),
          ),
          if (isDesktop) ...[
            TextButton.icon(
              onPressed: widget.onStartEngineering,
              icon: const Icon(Icons.radar, size: 18),
              label: const Text('Studio'),
            ),
            TextButton.icon(
              onPressed:
                  widget.onStartLearningCenter ?? widget.onStartTutorials,
              icon: const Icon(Icons.school_outlined, size: 18),
              label: const Text('Learn'),
            ),
            TextButton.icon(
              onPressed: widget.onStartVirtualLab ?? widget.onStartEngineering,
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const Text('Virtual Lab'),
            ),
            TextButton.icon(
              onPressed: _openDocsDialog,
              icon: const Icon(Icons.help_outline, size: 18),
              label: const Text('Docs'),
            ),
            const SizedBox(width: 8),
          ] else ...[
            IconButton(
              icon: const Icon(Icons.help_outline),
              tooltip: 'Documentation & Help',
              onPressed: _openDocsDialog,
            ),
          ],
          if (_maybeCircuit(context) != null)
            IconButton(
              tooltip: 'Toggle Light / Dark Theme',
              icon: Icon(
                Theme.of(context).brightness == Brightness.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
              ),
              onPressed: () => _maybeCircuit(context)?.toggleTheme(),
            ),
          const SizedBox(width: 4),
          if (!isCompact)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceVariant(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.border(context)),
              ),
              child: Text(
                roleLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary(context),
                ),
              ),
            ),
          const SizedBox(width: 8),
          if (isSignedIn)
            isCompact
                ? IconButton(
                    tooltip: 'Sign Out',
                    onPressed: () => auth.logout(),
                    icon: const Icon(Icons.logout, size: 20),
                  )
                : OutlinedButton.icon(
                    onPressed: () => auth.logout(),
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Sign Out'),
                  )
          else if (widget.onSignIn != null)
            isCompact
                ? IconButton.filled(
                    tooltip: 'Account / Sign In',
                    onPressed: widget.onSignIn,
                    icon: const Icon(Icons.login, size: 18),
                  )
                : FilledButton.icon(
                    onPressed: widget.onSignIn,
                    icon: const Icon(Icons.login, size: 16),
                    label: const Text('Account / Sign In'),
                  ),
        ],
      ),
    );
  }

  Widget _buildHeroSection(
    BuildContext context, {
    required bool isDesktop,
    required Color primary,
    required bool isDark,
    required Complex? gamma,
    required ReflectionMetrics refl,
    required PowerMetrics power,
  }) {
    final introCard = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: Icon(Icons.verified_outlined, size: 16, color: primary),
              label: const Text('IEEE-754 Double-Precision RF Core v3.0'),
              side: BorderSide(color: AppTheme.border(context)),
              backgroundColor: AppTheme.surface(context),
            ),
            Chip(
              avatar: Icon(Icons.lock_open_outlined,
                  size: 16, color: AppTheme.success(context)),
              label: Text(AppEnvConfig.isLocal
                  ? 'Offline Personal Workspace'
                  : AppEnvConfig.isEmulator
                      ? 'Emulator Development Workspace'
                      : 'Online Firebase + Offline Mode'),
              side: BorderSide(color: AppTheme.border(context)),
              backgroundColor: AppTheme.surface(context),
            ),
            Chip(
              avatar: Icon(
                _offlineStatus.isReadyOffline
                    ? Icons.offline_pin_outlined
                    : Icons.cloud_queue_outlined,
                size: 16,
                color: _offlineStatus.isReadyOffline
                    ? AppTheme.success(context)
                    : AppTheme.warning(context),
              ),
              label: Text(_offlineStatus.label),
              side: BorderSide(color: AppTheme.border(context)),
              backgroundColor: AppTheme.surface(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Transmission Line & Smith Chart Engineering Laboratory',
          style: TextStyle(
            fontSize: isDesktop ? 34 : 26,
            fontWeight: FontWeight.w800,
            height: 1.15,
            color: AppTheme.textPrimary(context),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Built for undergraduate students, postgraduates, faculty, and RF engineers. '
          'Analyze complex loads, design single/double-stub, L, Pi, T, and quarter-wave networks, '
          'inspect Touchstone S1P/S2P measurements, and conduct structured virtual experiments.',
          style: TextStyle(
            fontSize: 15,
            height: 1.5,
            color: AppTheme.textSecondary(context),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: widget.onStartEngineering,
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
              icon: const Icon(Icons.radar),
              label: const Text('Open Engineering Studio'),
            ),
            OutlinedButton.icon(
              onPressed:
                  widget.onStartLearningCenter ?? widget.onStartTutorials,
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
              icon: const Icon(Icons.school_outlined),
              label: const Text('Learn & Practice'),
            ),
            OutlinedButton.icon(
              onPressed: widget.onOpenStudentWorkspace ?? widget.onStartExam,
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
              icon: const Icon(Icons.assignment_ind_outlined),
              label: const Text('Student Workspace'),
            ),
            OutlinedButton.icon(
              onPressed: widget.onOpenFacultyWorkspace ??
                  widget.onSignIn ??
                  widget.onStartEngineering,
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
              icon: const Icon(Icons.co_present_outlined),
              label: const Text('Faculty Workspace'),
            ),
          ],
        ),
      ],
    );

    final previewCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.track_changes, color: primary, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Interactive Smith Chart Preview',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: _applyPreviewAndOpenStudio,
                  child: const Text('Simulate in Studio →'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (ctx, box) {
                final sideNarrow = box.maxWidth < 430;
                final chartWidget = Center(
                  child: GestureDetector(
                    onTapDown: (details) =>
                        _handlePreviewTap(details.localPosition, 196.0),
                    child: SizedBox(
                      width: 196,
                      height: 196,
                      child: CustomPaint(
                        painter: _InteractivePreviewPainter(
                          gamma: gamma ?? ComplexMath.zero,
                          primaryColor: primary,
                          gridColor: AppTheme.border(context),
                          accentColor: AppTheme.warning(context),
                          isDark: isDark,
                        ),
                      ),
                    ),
                  ),
                );
                final metricsPanel = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _metricRow(
                      context,
                      'Load Z',
                      '${_previewR.toStringAsFixed(1)} ${_previewX >= 0 ? '+' : '-'} j${_previewX.abs().toStringAsFixed(1)} Ω',
                    ),
                    _metricRow(
                      context,
                      'Reflection |Γ|',
                      '${refl.magnitude.format(decimals: 3)} ∠ ${refl.phaseDeg.format(decimals: 1, unit: '°')}',
                    ),
                    _metricRow(
                      context,
                      'VSWR',
                      refl.vswr.format(decimals: 2),
                    ),
                    _metricRow(
                      context,
                      'Return Loss',
                      refl.returnLossDb.format(decimals: 2, unit: 'dB'),
                    ),
                    _metricRow(
                      context,
                      'Accepted Power',
                      power.acceptedPowerPercent.format(decimals: 1, unit: '%'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _presetButton('50 Ω Match', 50, 0),
                        _presetButton('75+j50', 75, 50),
                        _presetButton('25-j40', 25, -40),
                      ],
                    ),
                  ],
                );
                if (sideNarrow) {
                  return Column(
                    children: [
                      chartWidget,
                      const SizedBox(height: 12),
                      metricsPanel,
                    ],
                  );
                }
                return Row(
                  children: [
                    chartWidget,
                    const SizedBox(width: 16),
                    Expanded(child: metricsPanel),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    'R (${_previewR.round()}Ω)',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _previewR.clamp(0, 200),
                    min: 0,
                    max: 200,
                    onChanged: (v) => setState(() => _previewR = v),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    'X (${_previewX.round()}Ω)',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _previewX.clamp(-150, 150),
                    min: -150,
                    max: 150,
                    onChanged: (v) => setState(() => _previewX = v),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(flex: 6, child: introCard),
          const SizedBox(width: 28),
          Expanded(flex: 5, child: previewCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        introCard,
        const SizedBox(height: 20),
        previewCard,
      ],
    );
  }

  void _handlePreviewTap(Offset local, double size) {
    final center = size / 2.0;
    final radius = size * 0.44;
    final gx = (local.dx - center) / radius;
    final gy = -(local.dy - center) / radius;
    final mag = math.sqrt(gx * gx + gy * gy);
    var gamma = Complex(gx, gy);
    if (mag >= 0.96) {
      gamma = Complex(gx / mag * 0.96, gy / mag * 0.96);
    }
    final z = ReflectionCalculator.gammaToImpedance(gamma, _previewZ0);
    if (z.isFinite && z.value != null) {
      setState(() {
        _previewR = z.value!.real.clamp(0.0, 200.0);
        _previewX = z.value!.imaginary.clamp(-150.0, 150.0);
      });
    }
  }

  Widget _presetButton(String label, double r, double x) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      visualDensity: VisualDensity.compact,
      onPressed: () => setState(() {
        _previewR = r;
        _previewX = x;
      }),
    );
  }

  Widget _metricRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary(context),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
                color: AppTheme.textPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(
    BuildContext context,
    String title,
    String subtitle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.textPrimary(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.textSecondary(context),
          ),
        ),
      ],
    );
  }

  Widget _buildModuleGrid(
    BuildContext context, {
    required double width,
    required List<_ModuleCardData> cards,
  }) {
    final cols = width >= 1060 ? 3 : (width >= 640 ? 2 : 1);
    const spacing = 14.0;
    return LayoutBuilder(
      builder: (ctx, box) {
        final itemWidth = (box.maxWidth - (cols - 1) * spacing) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards.map((card) {
            return SizedBox(
              width: itemWidth,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: card.onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: card.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(card.icon, color: card.accent),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.arrow_forward,
                              size: 16,
                              color: AppTheme.textMuted(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          card.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          card.subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildScientificTrustPanel(BuildContext context, double width) {
    final primary = AppTheme.primary(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.fact_check_outlined, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Scientific Integrity & Numerical Verification',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '• One Shared Pure-Dart RF Engine: Smith Chart markers, Matching Studio, Virtual Lab snapshots, VNA analysis, and Tutor outputs execute the exact same deterministic solver in lib/core/rf/.\n'
              '• Exact Singularity & Physical Scaling: Ideal matched, open, and short states never coerce into 999 or NaN; frequency sweeps keep physical lengths fixed using velocity factor λ_g = c · VF / f.\n'
              '• Independent Cross-Check: Automated Dart unit tests compare outputs against independent Python analytical and Touchstone reference fixtures (validation/reference_fixtures.json).\n'
              '• Privacy & Authentic Data: Laboratory observations store actual captured circuit snapshots rather than fabricated experimental records.',
              style: TextStyle(
                fontSize: 13,
                height: 1.55,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModuleCardData {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  const _ModuleCardData({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });
}

class _InteractivePreviewPainter extends CustomPainter {
  final Complex gamma;
  final Color primaryColor;
  final Color gridColor;
  final Color accentColor;
  final bool isDark;

  const _InteractivePreviewPainter({
    required this.gamma,
    required this.primaryColor,
    required this.gridColor,
    required this.accentColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.44;

    final borderPaint = Paint()
      ..color = gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final subtleGrid = Paint()
      ..color = gridColor.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    // Outer unit circle |Gamma| = 1
    canvas.drawCircle(center, radius, borderPaint);

    // Real axis
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      subtleGrid,
    );

    // Constant resistance circles r = 0.5, 1.0, 2.0
    for (final r in [0.5, 1.0, 2.0]) {
      final cr = radius / (1.0 + r);
      final cx = center.dx + (r / (1.0 + r)) * radius;
      canvas.drawCircle(Offset(cx, center.dy), cr, subtleGrid);
    }

    // Constant reactance arcs x = ±1.0 clipped to unit circle
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
    );
    for (final x in [-1.0, 1.0, -0.5, 0.5]) {
      final xr = radius / x.abs();
      final cy = center.dy - (1.0 / x) * radius;
      canvas.drawCircle(Offset(center.dx + radius, cy), xr, subtleGrid);
    }
    canvas.restore();

    // VSWR circle for active |Gamma|
    final gMag = gamma.abs().clamp(0.0, 1.0);
    if (gMag > 0.02) {
      final vswrPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      canvas.drawCircle(center, gMag * radius, vswrPaint);
    }

    // Matched center crosshair
    canvas.drawCircle(
      center,
      3.5,
      Paint()..color = isDark ? Colors.white54 : Colors.black45,
    );

    // Active load marker
    final pt = Offset(
      center.dx + gamma.real.clamp(-1.0, 1.0) * radius,
      center.dy - gamma.imaginary.clamp(-1.0, 1.0) * radius,
    );
    canvas.drawLine(
      center,
      pt,
      Paint()
        ..color = primaryColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(pt, 6.5, Paint()..color = primaryColor);
    canvas.drawCircle(
      pt,
      6.5,
      Paint()
        ..color = isDark ? Colors.white : Colors.black87
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _InteractivePreviewPainter oldDelegate) {
    return oldDelegate.gamma != gamma ||
        oldDelegate.isDark != isDark ||
        oldDelegate.primaryColor != primaryColor;
  }
}
