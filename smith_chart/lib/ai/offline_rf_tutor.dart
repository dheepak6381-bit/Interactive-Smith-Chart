import 'package:complex/complex.dart';
import 'package:smith_chart/ai/circuit_context_snapshot.dart';
import 'package:smith_chart/ai/local_model_engine.dart';
import 'package:smith_chart/ai/nlp_engine.dart';
import 'package:smith_chart/ai/on_device_llm_service.dart';
import 'package:smith_chart/ai/rf_knowledge_loader.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';

enum TutorLanguage { english, tamil, tanglish }

enum TutorPedagogyMode {
  standard,
  beginner,
  advanced,
  stepByStep,
  hint,
  viva,
}

/// Active AI execution mode surfaced honestly in the UI.
enum TutorExecutionTier {
  localLlm,
  knowledgeRetrieval,
  deterministicSolver,
}

extension TutorExecutionTierLabel on TutorExecutionTier {
  String get shortLabel {
    switch (this) {
      case TutorExecutionTier.localLlm:
        return 'Mode A: On-Device GGUF + RF Engine';
      case TutorExecutionTier.knowledgeRetrieval:
        return 'Mode B: Local RF Knowledge + Engine';
      case TutorExecutionTier.deterministicSolver:
        return 'Mode C: Deterministic RF Solver';
    }
  }
}

class OfflineTutorResponse {
  final String markdown;
  final TutorExecutionTier tierUsed;
  final String provenanceNote;
  final String? matchedTopicId;
  final int? recommendedExperimentId;
  final List<CircuitElement>? suggestedElementsToAdd;
  final double? suggestedZ0;
  final double? suggestedFrequencyHz;
  final bool requiresUserConfirmationForCircuitEdit;
  final NIpResult? studioCommandResult;

  const OfflineTutorResponse({
    required this.markdown,
    required this.tierUsed,
    required this.provenanceNote,
    this.matchedTopicId,
    this.recommendedExperimentId,
    this.suggestedElementsToAdd,
    this.suggestedZ0,
    this.suggestedFrequencyHz,
    this.requiresUserConfirmationForCircuitEdit = false,
    this.studioCommandResult,
  });
}

/// Unified completely offline RF AI tutor implementing a 3-tier fallback chain:
/// - Tier 1 (Mode A): Optional on-device GGUF LLM (Android hardware) + Verified RF Engine
/// - Tier 2 (Mode B): Bundled local RF Knowledge Base + Structured Multilingual Explanation
/// - Tier 3 (Mode C): Deterministic Pure Dart RF Solver & Formula Tutor
class OfflineRfTutor {
  final OnDeviceLlmService llmService;
  RfKnowledgeRepository? _kbOverride;

  OfflineRfTutor({
    OnDeviceLlmService? llmService,
    RfKnowledgeRepository? knowledgeRepository,
  })  : llmService = llmService ?? OnDeviceLlmService.instance,
        _kbOverride = knowledgeRepository;

  Future<RfKnowledgeRepository> _getKnowledgeBase() async {
    if (_kbOverride != null) return _kbOverride!;
    _kbOverride = await RfKnowledgeRepository.loadBundled();
    return _kbOverride!;
  }

  /// Processes any student/engineer prompt against read-only [CircuitContextSnapshot]
  /// with optional [tryLocalLlm] (Mode A) falling back smoothly to Mode B / Mode C.
  Future<OfflineTutorResponse> ask({
    required String query,
    required CircuitContextSnapshot snapshot,
    TutorLanguage language = TutorLanguage.english,
    TutorPedagogyMode mode = TutorPedagogyMode.standard,
    bool tryLocalLlm = true,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const OfflineTutorResponse(
        markdown: 'Ask an RF engineering question, verify an answer, or type a Smith Chart command.',
        tierUsed: TutorExecutionTier.deterministicSolver,
        provenanceNote: 'SMITH CHART.IO Offline Tutor',
      );
    }

    // 1. Honor Exam Mode strictly before any solver or KB hint.
    if (snapshot.isExamMode) {
      final examGuard = NLPEngine.process(trimmed, isExamMode: true);
      if (examGuard.response.contains('Security Alert')) {
        return OfflineTutorResponse(
          markdown: examGuard.response,
          tierUsed: TutorExecutionTier.deterministicSolver,
          provenanceNote: 'Exam Mode Policy Guard',
        );
      }
    }

    // Auto-detect explicit language overrides in query text (e.g. "in Tamil", "in Tanglish").
    final lower = trimmed.toLowerCase();
    var effectiveLanguage = language;
    if (lower.contains('tamil') && !lower.contains('tanglish')) {
      effectiveLanguage = TutorLanguage.tamil;
    } else if (lower.contains('tanglish')) {
      effectiveLanguage = TutorLanguage.tanglish;
    }

    // 2. Check explicit direct Studio manipulation commands (`add load ...`, `set zo ...`, `practice`, `reverse solve`)
    final nlp = NLPEngine.process(trimmed, isExamMode: snapshot.isExamMode);
    if (nlp.type == IntentType.command ||
        nlp.type == IntentType.example ||
        nlp.type == IntentType.reverseSolve) {
      return OfflineTutorResponse(
        markdown: nlp.response,
        tierUsed: TutorExecutionTier.deterministicSolver,
        provenanceNote: 'Deterministic NLP Command & RF Solver (${RfConstants.engineVersion})',
        studioCommandResult: nlp,
      );
    }

    // 3. Always compute verified deterministic metrics first (Single Source of Truth!).
    final deterministicAnswer = _tryDeterministicEvaluation(
      trimmed,
      lower,
      snapshot,
      effectiveLanguage,
      mode,
    );

    // Check explicit numerical answer verification or mistake diagnosis first so math checks stay 100% deterministic.
    if (deterministicAnswer != null &&
        (_isVerificationOrMistakeQuery(lower) || _isCircuitAnalysisQuery(lower) || _isNumericalCalculationQuery(lower))) {
      // Optional Tier 1 phrasing enhancement on top of exact verified math if GGUF model is loaded
      if (tryLocalLlm) {
        final llmMarkdown = await _tryEnrichWithLocalLlm(
          userQuery: trimmed,
          groundedFactSheet: deterministicAnswer.markdown,
          snapshot: snapshot,
          language: effectiveLanguage,
        );
        if (llmMarkdown != null) {
          return OfflineTutorResponse(
            markdown: '$llmMarkdown\n\n---\n**Verified Pure Dart RF Engine Numbers:**\n${deterministicAnswer.markdown}',
            tierUsed: TutorExecutionTier.localLlm,
            provenanceNote: 'Mode A (On-Device GGUF + Verified RF Engine ${RfConstants.engineVersion})',
            matchedTopicId: deterministicAnswer.matchedTopicId,
            recommendedExperimentId: deterministicAnswer.recommendedExperimentId,
            suggestedElementsToAdd: deterministicAnswer.suggestedElementsToAdd,
            suggestedZ0: deterministicAnswer.suggestedZ0,
            suggestedFrequencyHz: deterministicAnswer.suggestedFrequencyHz,
            requiresUserConfirmationForCircuitEdit:
                deterministicAnswer.requiresUserConfirmationForCircuitEdit,
          );
        }
      }
      return deterministicAnswer;
    }

    // 4. Tier 2: Bundled Local Knowledge Base retrieval & structured explanation.
    final kb = await _getKnowledgeBase();
    final hits = kb.search(trimmed, limit: 2);

    if (hits.isNotEmpty) {
      final best = hits.first.entry;
      final kbMarkdown = _formatKnowledgeResponse(
        entry: best,
        snapshot: snapshot,
        language: effectiveLanguage,
        mode: mode,
        deterministicSupplemental: deterministicAnswer?.markdown,
      );

      if (tryLocalLlm) {
        final llmMarkdown = await _tryEnrichWithLocalLlm(
          userQuery: trimmed,
          groundedFactSheet: kbMarkdown,
          snapshot: snapshot,
          language: effectiveLanguage,
        );
        if (llmMarkdown != null) {
          return OfflineTutorResponse(
            markdown: llmMarkdown,
            tierUsed: TutorExecutionTier.localLlm,
            provenanceNote:
                'Mode A (On-Device GGUF grounded in KB:${best.id} & RF Engine ${RfConstants.engineVersion})',
            matchedTopicId: best.id,
            recommendedExperimentId: best.recommendedExperimentId,
            suggestedElementsToAdd: deterministicAnswer?.suggestedElementsToAdd,
            suggestedZ0: deterministicAnswer?.suggestedZ0,
            suggestedFrequencyHz: deterministicAnswer?.suggestedFrequencyHz,
            requiresUserConfirmationForCircuitEdit:
                deterministicAnswer?.requiresUserConfirmationForCircuitEdit ?? false,
          );
        }
      }

      return OfflineTutorResponse(
        markdown: kbMarkdown,
        tierUsed: TutorExecutionTier.knowledgeRetrieval,
        provenanceNote:
            'Mode B (Offline Knowledge Base: ${best.topic} • Refs: ${best.references.join('; ')})',
        matchedTopicId: best.id,
        recommendedExperimentId: best.recommendedExperimentId,
        suggestedElementsToAdd: deterministicAnswer?.suggestedElementsToAdd,
        suggestedZ0: deterministicAnswer?.suggestedZ0,
        suggestedFrequencyHz: deterministicAnswer?.suggestedFrequencyHz,
        requiresUserConfirmationForCircuitEdit:
            deterministicAnswer?.requiresUserConfirmationForCircuitEdit ?? false,
      );
    }

    // 5. Fallback if solver had an analytical answer (e.g., stub matching problem or general calculation)
    if (deterministicAnswer != null) {
      return deterministicAnswer;
    }
    if (nlp.type == IntentType.query || nlp.type == IntentType.labQuestion) {
      return OfflineTutorResponse(
        markdown: nlp.response,
        tierUsed: TutorExecutionTier.knowledgeRetrieval,
        provenanceNote: 'Mode B (Legacy Local Knowledge Matcher)',
        studioCommandResult: nlp.type == IntentType.labQuestion ? nlp : null,
      );
    }

    // 6. Optional Tier 1 only when strictly framed, else honest disclosure that topic is outside KB.
    if (tryLocalLlm) {
      final status = await llmService.inspectCapabilities();
      if (status.modelLoaded) {
        final llmOnly = await llmService.generateGroundedResponse(
          systemPrompt:
              'You are an offline RF & microwave tutor inside SMITH CHART.IO. Active circuit: ${snapshot.toPromptSummary()}. '
              'Never invent numerical measurement data. If unsure, state limitations clearly.',
          userPrompt: trimmed,
        );
        if (llmOnly != null) {
          return OfflineTutorResponse(
            markdown: llmOnly,
            tierUsed: TutorExecutionTier.localLlm,
            provenanceNote: 'Mode A (On-Device GGUF • Verify numerical calculations via RF Engine)',
          );
        }
      }
    }

    return OfflineTutorResponse(
      markdown: _formatOutsideKnowledgeBaseMessage(effectiveLanguage),
      tierUsed: TutorExecutionTier.deterministicSolver,
      provenanceNote: 'Mode C (Honest Offline Scope Notice • Zero Hallucination Policy)',
    );
  }

  Future<String?> _tryEnrichWithLocalLlm({
    required String userQuery,
    required String groundedFactSheet,
    required CircuitContextSnapshot snapshot,
    required TutorLanguage language,
  }) async {
    final status = await llmService.inspectCapabilities();
    if (!status.modelLoaded) return null;

    final langInstruction = switch (language) {
      TutorLanguage.english => 'Respond in clear engineering English.',
      TutorLanguage.tamil => 'Respond clearly in Tamil script (தமிழ்) while keeping RF equations and symbols in Latin/Unicode.',
      TutorLanguage.tanglish => 'Respond in helpful Tanglish (Tamil written in English letters) keeping RF equations accurate.',
    };

    final systemPrompt =
        'You are SMITH CHART.IO Offline RF Tutor. $langInstruction '
        'CRITICAL RULE: Copy all numerical results verbatim from the Grounded Fact Sheet; NEVER recalculate or alter numbers.\n'
        'Active Circuit: ${snapshot.toPromptSummary()}\n'
        'Grounded Fact Sheet:\n$groundedFactSheet';

    return llmService.generateGroundedResponse(
      systemPrompt: systemPrompt,
      userPrompt: userQuery,
    );
  }

  bool _isVerificationOrMistakeQuery(String lower) =>
      lower.contains('verify my answer') ||
      lower.contains('check my answer') ||
      lower.contains('explain my mistake') ||
      lower.contains('why is my answer wrong') ||
      lower.contains('wrong answer');

  bool _isCircuitAnalysisQuery(String lower) =>
      lower.contains('analyze my current circuit') ||
      lower.contains('analyse my current circuit') ||
      lower.contains('explain my circuit') ||
      lower.contains('explain my s2p') ||
      lower.contains('current circuit') ||
      lower.contains('suggest a suitable rf experiment') ||
      lower.contains('recommend experiment') ||
      lower.contains('suitable experiment');

  bool _isNumericalCalculationQuery(String lower) =>
      lower.contains('calculate reflection') ||
      lower.contains('calculate vswr') ||
      lower.contains('solve single') ||
      lower.contains('solve double') ||
      lower.contains('single-stub') ||
      lower.contains('match zl') ||
      (lower.contains('calculate') && (lower.contains('z=') || lower.contains('load') || lower.contains('vswr') || lower.contains('gamma')));

  OfflineTutorResponse? _tryDeterministicEvaluation(
    String raw,
    String lower,
    CircuitContextSnapshot snapshot,
    TutorLanguage lang,
    TutorPedagogyMode mode,
  ) {
    // A. Verify my answer / Explain my mistake
    if (_isVerificationOrMistakeQuery(lower)) {
      return _handleVerifyOrMistake(raw, lower, snapshot, lang);
    }

    // B. Suggest an appropriate virtual lab experiment
    if (lower.contains('suggest a suitable rf experiment') ||
        lower.contains('recommend') && lower.contains('experiment')) {
      return _handleRecommendExperiment(snapshot, lang);
    }

    // C. Analyze S2P/S1P / Current Circuit
    if (lower.contains('explain my s2p') || lower.contains('explain my s1p')) {
      return _handleExplainTouchstone(snapshot, lang);
    }
    if (lower.contains('analyze my current circuit') ||
        lower.contains('analyse my current circuit') ||
        lower.contains('explain my circuit')) {
      return _handleAnalyzeCurrentCircuit(snapshot, lang, mode);
    }

    // D. Single-Stub Solve (either inline Z_L=... or active load)
    if (lower.contains('solve single') || lower.contains('solve this') || lower.contains('single-stub matching problem')) {
      final parsedLoad = _parseInlineImpedanceAndZ0(raw, fallbackLoad: snapshot.loadImpedance, fallbackZ0: snapshot.z0Ohm);
      if (parsedLoad.load != null) {
        final match = LocalModelEngine.solveWithStatus(
          parsedLoad.load!,
          parsedLoad.z0,
          snapshot.frequencyHz,
          isDoubleStub: false,
        );
        if (!match.hasSolutions) {
          return OfflineTutorResponse(
            markdown: '**Single-Stub Analysis (Z_L = ${ComplexMath.formatRect(parsedLoad.load!, decimals: 2, unit: 'Ω')}, Z₀ = ${parsedLoad.z0} Ω)**\n\n'
                'Status: **${match.status.name}** — ${match.message}',
            tierUsed: TutorExecutionTier.deterministicSolver,
            provenanceNote: 'Mode C (Deterministic MatchingSolver ${RfConstants.engineVersion})',
          );
        }
        final b1 = match.solutions.first;
        final lines = StringBuffer()
          ..writeln('### Deterministic Single Shunt-Stub Solution')
          ..writeln('Load: **${ComplexMath.formatRect(parsedLoad.load!, decimals: 2, unit: 'Ω')}**, Reference: **Z₀ = ${parsedLoad.z0.toStringAsFixed(1)} Ω**, f = **${UnitConverter.formatFrequency(snapshot.frequencyHz)}**\n')
          ..writeln('**Verified Branch 1 (shorter line toward generator):**');
        for (final el in b1.elements) {
          lines.writeln('- ${el.kind.name}: `${el.value.toStringAsFixed(4)} ${el.isElectricalLength ? 'λ' : 'm'}`');
        }
        lines.writeln('\nVerified residual `|Γ| = ${b1.residualGammaMag.toStringAsExponential(2)}`');
        if (match.solutions.length > 1) {
          final b2 = match.solutions[1];
          lines.writeln('\n**Alternative Branch 2:**');
          for (final el in b2.elements) {
            lines.writeln('- ${el.kind.name}: `${el.value.toStringAsFixed(4)} ${el.isElectricalLength ? 'λ' : 'm'}`');
          }
        }
        return OfflineTutorResponse(
          markdown: lines.toString().trim(),
          tierUsed: TutorExecutionTier.deterministicSolver,
          provenanceNote: 'Mode C (Exact Analytical MatchingSolver ${RfConstants.engineVersion})',
          matchedTopicId: 'single_stub_matching',
          recommendedExperimentId: 10,
          suggestedElementsToAdd: b1.elements.map(circuitElementFromSpec).toList(),
          suggestedZ0: parsedLoad.z0,
          suggestedFrequencyHz: snapshot.frequencyHz,
          requiresUserConfirmationForCircuitEdit: true,
        );
      }
    }

    // E. Calculate Γ / VSWR / Return Loss from either inline impedance OR active circuit
    if (lower.contains('calculate reflection') ||
        lower.contains('calculate vswr') ||
        lower.contains('calculate return loss') ||
        (lower.contains('calculate') && (lower.contains('gamma') || lower.contains('vswr') || lower.contains('rl')))) {
      final parsed = _parseInlineImpedanceAndZ0(
        raw,
        fallbackLoad: snapshot.inputImpedance ?? snapshot.loadImpedance,
        fallbackZ0: snapshot.z0Ohm,
      );
      if (parsed.load != null) {
        final z = parsed.load!;
        final z0 = parsed.z0;
        final eval = ReflectionCalculator.impedanceToGamma(ImpedanceValue.fromComplex(z), z0);
        final refl = ReflectionCalculator.fromGamma(eval);
        final pwr = PowerCalculator.fromGamma(eval);
        final zNorm = Complex(z.real / z0, z.imaginary / z0);

        final md = '### Deterministic RF Calculation (${lang == TutorLanguage.tamil ? 'தமிழ் + Math' : 'Verified Engine'})\n'
            'Using active/parsed **Z = ${ComplexMath.formatRect(z, decimals: 2, unit: 'Ω')}**, **Z₀ = ${z0.toStringAsFixed(2)} Ω**:\n\n'
            '- **Normalized Impedance (z = Z/Z₀):** `${ComplexMath.formatRect(zNorm, decimals: 4)}`\n'
            '- **Reflection Coefficient (Γ):** `${ComplexMath.formatRect(eval!, decimals: 4)}` = `${ComplexMath.formatPolar(eval, magDecimals: 4, angleDecimals: 2)}`\n'
            '- **VSWR:** `${refl.vswr.format(decimals: 4)}`\n'
            '- **Return Loss (RL):** `${refl.returnLossDb.format(decimals: 2, unit: 'dB')}` (`S11 = ${refl.s11Db.format(decimals: 2, unit: 'dB')}`)\n'
            '- **Mismatch Loss:** `${pwr.mismatchLossDb.format(decimals: 2, unit: 'dB')}`\n'
            '- **Accepted / Reflected Power:** `${pwr.acceptedPowerPercent.format(decimals: 2, unit: '%')}` accepted / `${pwr.reflectedPowerPercent.format(decimals: 2, unit: '%')}` reflected *(excludes radiation efficiency)*';
        return OfflineTutorResponse(
          markdown: md,
          tierUsed: TutorExecutionTier.deterministicSolver,
          provenanceNote: 'Mode C (Pure Dart ReflectionCalculator & PowerCalculator ${RfConstants.engineVersion})',
          matchedTopicId: 'reflection_vswr_rl',
          recommendedExperimentId: 3,
        );
      }
    }

    return null;
  }

  OfflineTutorResponse _handleVerifyOrMistake(
    String raw,
    String lower,
    CircuitContextSnapshot snapshot,
    TutorLanguage lang,
  ) {
    final numMatch = RegExp(r'[-+]?[0-9]*\.?[0-9]+').firstMatch(raw);
    if (numMatch == null) {
      return OfflineTutorResponse(
        markdown: 'Please include your calculated value so I can check it against your active circuit (for example: `Verify my answer VSWR = 2.0` or `Explain my mistake RL = -9.54 dB`).\n\n'
            'Active Circuit **VSWR = ${snapshot.vswr.format(decimals: 4)}**, **RL = ${snapshot.returnLossDb.format(decimals: 2, unit: 'dB')}**, **|Γ| = ${snapshot.gamma?.abs().toStringAsFixed(4) ?? 'N/A'}**.',
        tierUsed: TutorExecutionTier.deterministicSolver,
        provenanceNote: 'Mode C (Deterministic Answer Checker)',
      );
    }

    final entered = double.tryParse(numMatch.group(0) ?? '');
    if (entered == null) {
      return const OfflineTutorResponse(
        markdown: 'Could not parse a finite number in your message.',
        tierUsed: TutorExecutionTier.deterministicSolver,
        provenanceNote: 'Mode C',
      );
    }

    final actualVswr = snapshot.vswr.value;
    final actualGammaMag = snapshot.gamma?.abs();
    final actualRl = snapshot.returnLossDb.value;

    // Detect Return Loss vs S11 dB sign mistake automatically
    if (lower.contains('rl') || lower.contains('return loss') || entered < 0) {
      if (actualRl != null) {
        if ((entered + actualRl).abs() <= 0.3 && entered < 0) {
          return OfflineTutorResponse(
            markdown: '### Common Convention Pitfall Detected\n'
                'You entered **$entered dB**, which is **S11 (dB) = 20 log₁₀(|Γ|)** (negative for passive loads).\n'
                'By IEEE/microwave convention, **Return Loss is positive:** `RL = -20 log₁₀(|Γ|) = +${actualRl.toStringAsFixed(2)} dB`.',
            tierUsed: TutorExecutionTier.deterministicSolver,
            provenanceNote: 'Mode C (Sign-Convention Diagnostic)',
          );
        }
        final diff = (entered - actualRl).abs();
        return OfflineTutorResponse(
          markdown: diff <= 0.2
              ? '**Correct!** Your Return Loss `${entered.toStringAsFixed(2)} dB` agrees with RF Engine `${actualRl.toStringAsFixed(2)} dB` (Δ = ${diff.toStringAsFixed(3)} dB).'
              : '**Mismatch in Return Loss:** You entered `$entered dB`, whereas RF Engine gives `${actualRl.toStringAsFixed(2)} dB` for `|Γ| = ${actualGammaMag?.toStringAsFixed(4)}`. Check `RL = -20 log₁₀(|Γ|)`.',
          tierUsed: TutorExecutionTier.deterministicSolver,
          provenanceNote: 'Mode C (Return Loss Verifier)',
        );
      }
    }

    // Detect |Γ| vs VSWR confusion
    if (lower.contains('gamma') || lower.contains('reflection')) {
      if (actualGammaMag != null) {
        final diff = (entered - actualGammaMag).abs();
        return OfflineTutorResponse(
          markdown: diff <= 0.03
              ? '**Correct!** Your |Γ| = `${entered.toStringAsFixed(4)}` matches `${actualGammaMag.toStringAsFixed(4)}` (Δ = ${diff.toStringAsFixed(4)}).'
              : '**Difference in |Γ|:** You gave `$entered`; active circuit has `|Γ| = ${actualGammaMag.toStringAsFixed(4)}`. Remember `Γ = (Z_in - Z₀)/(Z_in + Z₀)` using Z₀ = ${snapshot.z0Ohm} Ω (did you forget to normalize?).',
          tierUsed: TutorExecutionTier.deterministicSolver,
          provenanceNote: 'Mode C (|Γ| Verifier)',
        );
      }
    }

    // Default VSWR verification + mistake clues
    if (actualVswr == null || !actualVswr.isFinite) {
      return OfflineTutorResponse(
        markdown: 'For the current active circuit, VSWR is **${snapshot.vswr.format()}** (total reflection at passive boundary). Your value `$entered` cannot match an infinite standing-wave ratio.',
        tierUsed: TutorExecutionTier.deterministicSolver,
        provenanceNote: 'Mode C (VSWR Singularity Check)',
      );
    }

    final diff = (entered - actualVswr).abs();
    if (diff <= 0.05) {
      return OfflineTutorResponse(
        markdown: '**Verified Correct!** Your VSWR `${entered.toStringAsFixed(3)}` matches the RF Engine `${actualVswr.toStringAsFixed(4)}` (error = `${diff.toStringAsFixed(4)}`).',
        tierUsed: TutorExecutionTier.deterministicSolver,
        provenanceNote: 'Mode C (VSWR Tolerance ≤ 0.05 Passed)',
      );
    }

    // Check specific mistake signatures:
    final clues = <String>[];
    if (entered < 1.0 && actualGammaMag != null) {
      if ((entered - actualGammaMag).abs() <= 0.04) {
        clues.add('Your value looks like `|Γ| = ${actualGammaMag.toStringAsFixed(3)}` rather than `VSWR = (1+|Γ|)/(1-|Γ|)`.');
      } else if ((entered - 1.0 / actualVswr).abs() <= 0.05) {
        clues.add('You inverted the ratio `(1 - |Γ|)/(1 + |Γ|)` (always `< 1`). Passive VSWR is always `≥ 1`.');
      }
    }
    if (snapshot.loadImpedance != null) {
      final r = snapshot.loadImpedance!.real;
      if (r > 0 && ((r / snapshot.z0Ohm) - entered).abs() < 0.05 && snapshot.loadImpedance!.imaginary.abs() > 1) {
        clues.add('You computed `R_L / Z₀` ignoring the imaginary reactance `jX_L`!');
      }
    }

    final clueText = clues.isEmpty
        ? 'Double-check `Γ = (Z_in - Z₀)/(Z_in + Z₀)` first, then compute `VSWR = (1 + |Γ|)/(1 - |Γ|)`.'
        : clues.join(' ');

    return OfflineTutorResponse(
      markdown: '### Verification Result: Needs Correction\n'
          '- **Your Answer:** `$entered`\n'
          '- **Verified RF Engine VSWR:** `${actualVswr.toStringAsFixed(4)}` (|Δ| = ${diff.toStringAsFixed(4)})\n'
          '- **Diagnostic:** $clueText',
      tierUsed: TutorExecutionTier.deterministicSolver,
      provenanceNote: 'Mode C (Deterministic Mistake Analyzer)',
    );
  }

  OfflineTutorResponse _handleAnalyzeCurrentCircuit(
    CircuitContextSnapshot snapshot,
    TutorLanguage lang,
    TutorPedagogyMode mode,
  ) {
    final zin = snapshot.inputImpedance != null
        ? ComplexMath.formatRect(snapshot.inputImpedance!, decimals: 2, unit: 'Ω')
        : '∞ (Open/Undefined)';
    final gammaStr = snapshot.gamma != null
        ? ComplexMath.formatPolar(snapshot.gamma!, magDecimals: 4, angleDecimals: 2)
        : 'N/A';

    final statusSummary = snapshot.vswr.isFinite && (snapshot.vswr.value ?? 99) <= 1.5
        ? (lang == TutorLanguage.tamil
            ? 'சிறந்த பொருத்தம் (Well-Matched: VSWR ≤ 1.5)'
            : lang == TutorLanguage.tanglish
                ? 'Super! Well-Matched circuit (VSWR ≤ 1.5)'
                : 'Well-Matched (VSWR ≤ 1.5)')
        : (lang == TutorLanguage.tamil
            ? 'பொருத்தமின்மை உள்ளது — Matching Studio மூலம் சரிசெய்யலாம்.'
            : lang == TutorLanguage.tanglish
                ? 'Konjam mismatch irukku — T-line/stub add panni match pannalam.'
                : 'Mismatched — consider Single-Stub, Quarter-Wave, or L/Pi matching.');

    final md = switch (lang) {
      TutorLanguage.tamil => '### தற்போதைய சுற்று பகுப்பாய்வு (RF Engine ${RfConstants.engineVersion})\n'
          '- **நிலை:** $statusSummary\n'
          '- **உள்ளீட்டு மின்மறுப்பு (Z_in):** `$zin`\n'
          '- **Γ:** `$gammaStr` | **VSWR:** `${snapshot.vswr.format(decimals: 3)}`\n'
          '- **Return Loss:** `${snapshot.returnLossDb.format(decimals: 2, unit: 'dB')}`\n'
          '- **ஏற்றுக்கொள்ளப்பட்ட சக்தி (Accepted):** `${snapshot.acceptedPowerPercent.format(decimals: 2, unit: '%')}`\n'
          '- **கூறுகள்:** ${snapshot.elementDescriptions.join(' → ')}',
      TutorLanguage.tanglish => '### Active Circuit Analysis (RF Engine ${RfConstants.engineVersion})\n'
          '- **Status:** $statusSummary\n'
          '- **Z_in:** `$zin` (Z₀ = ${snapshot.z0Ohm} Ω, f = ${UnitConverter.formatFrequency(snapshot.frequencyHz)})\n'
          '- **Γ:** `$gammaStr` | **VSWR:** `${snapshot.vswr.format(decimals: 3)}` | **RL:** `${snapshot.returnLossDb.format(decimals: 2, unit: 'dB')}`\n'
          '- **Accepted Power (1−|Γ|²):** `${snapshot.acceptedPowerPercent.format(decimals: 2, unit: '%')}` *(Radiation efficiency thaniyana parameter)*\n'
          '- **Elements:** ${snapshot.elementDescriptions.join(' → ')}',
      TutorLanguage.english => '### Active Circuit Analysis (Pure Dart RF Engine ${RfConstants.engineVersion})\n'
          '- **Match Status:** $statusSummary\n'
          '- **Operating Conditions:** `Z₀ = ${snapshot.z0Ohm.toStringAsFixed(1)} Ω`, `f = ${UnitConverter.formatFrequency(snapshot.frequencyHz)}`\n'
          '- **Input Impedance (Z_in):** `$zin`\n'
          '- **Reflection Coefficient (Γ):** `$gammaStr`\n'
          '- **VSWR:** `${snapshot.vswr.format(decimals: 4)}` | **Return Loss:** `${snapshot.returnLossDb.format(decimals: 2, unit: 'dB')}` (`S11 = ${snapshot.s11Db.format(decimals: 2, unit: 'dB')}`)\n'
          '- **Accepted Power Fraction:** `${snapshot.acceptedPowerPercent.format(decimals: 2, unit: '%')}` | **Mismatch Loss:** `${snapshot.mismatchLossDb.format(decimals: 2, unit: 'dB')}`\n'
          '- **Network Chain:** ${snapshot.elementDescriptions.join(' → ')}'
          '${mode == TutorPedagogyMode.hint ? '\n\n**Hint:** Rotate toward the `r=1` or `g=1` circle first using a transmission line, then cancel the remaining reactive/susceptance term!' : ''}',
    };

    return OfflineTutorResponse(
      markdown: md,
      tierUsed: TutorExecutionTier.deterministicSolver,
      provenanceNote: 'Mode C (Live Read-Only CircuitContextSnapshot + RF Engine)',
      matchedTopicId: 'reflection_vswr_rl',
      recommendedExperimentId: snapshot.hasS1P ? 15 : 10,
    );
  }

  OfflineTutorResponse _handleExplainTouchstone(
    CircuitContextSnapshot snapshot,
    TutorLanguage lang,
  ) {
    final s1pStatus = snapshot.hasS1P
        ? 'An `.s1p` dataset (**${snapshot.s1pName ?? 'Loaded S1P'}**, ${snapshot.s1pPointCount} measured points) is currently loaded in your circuit.'
        : 'No Touchstone file is active in Studio yet. Open **VNA / S1P & S2P Analyzer** from the homepage or Studio toolbar to import `.s1p` or `.s2p` files offline.';

    return OfflineTutorResponse(
      markdown: '### Touchstone VNA (.s1p / .s2p) Measurement Analysis\n'
          '$s1pStatus\n\n'
          '- **S11 / Return Loss:** `RL = -20 log₁₀(|S11|)` measures input port match (larger positive RL = better match).\n'
          '- **S21 / Insertion Loss:** `IL = -20 log₁₀(|S21|)` measures forward power transmission across a 2-port DUT.\n'
          '- **Two-Port Conversions:** The VNA Analyzer converts S-matrices into exact **Z, Y, and ABCD** matrices at the selected frequency marker when `det(I - S) ≠ 0`.',
      tierUsed: TutorExecutionTier.knowledgeRetrieval,
      provenanceNote: 'Mode B (Offline S2P/VNA Reference + Active Circuit Context)',
      matchedTopicId: 'vna_s_parameters_s1p_s2p',
      recommendedExperimentId: 15,
    );
  }

  OfflineTutorResponse _handleRecommendExperiment(
    CircuitContextSnapshot snapshot,
    TutorLanguage lang,
  ) {
    int expId;
    String reason;
    if (snapshot.hasS1P) {
      expId = 15;
      reason = 'Experiment 15: Virtual VNA & Measured S11 Analysis (since a Touchstone dataset is active).';
    } else if (snapshot.loadImpedance != null && snapshot.loadImpedance!.real == 0) {
      expId = 2;
      reason = 'Experiment 2: Short, Open & Purely Reactive Loads (your current load has zero resistance).';
    } else if ((snapshot.vswr.value ?? 1.0) > 2.5) {
      expId = 10;
      reason = 'Experiment 10: Single-Stub Impedance Matching (VSWR > 2.5; ideal to practice g=1 matching).';
    } else {
      expId = 13;
      reason = 'Experiment 13: Frequency Response and Bandwidth (test physical-length VSWR ≤ 2 passband).';
    }
    return OfflineTutorResponse(
      markdown: '### Suggested Virtual Lab Experiment\n'
          'Based on your active circuit (**VSWR = ${snapshot.vswr.format(decimals: 2)}**), I recommend:\n\n'
          '**$reason**\n\n'
          'Open **Virtual RF Laboratory** to run Guided or Independent mode, record real circuit observations, and export a PDF lab record offline.',
      tierUsed: TutorExecutionTier.knowledgeRetrieval,
      provenanceNote: 'Mode B (Adaptive Virtual Lab Recommender)',
      matchedTopicId: 'viva_virtual_labs_guide',
      recommendedExperimentId: expId,
    );
  }

  String _formatKnowledgeResponse({
    required RfKnowledgeEntry entry,
    required CircuitContextSnapshot snapshot,
    required TutorLanguage language,
    required TutorPedagogyMode mode,
    String? deterministicSupplemental,
  }) {
    final buf = StringBuffer()..writeln('### ${entry.topic}');

    if (mode == TutorPedagogyMode.viva) {
      buf.writeln('#### Viva Questions & Verified Answers');
      for (final qa in entry.vivaQa) {
        buf.writeln('- **Q:** ${qa.question}\n  **A:** ${qa.answer}');
      }
      if (entry.vivaQa.isEmpty) {
        buf.writeln(entry.summaryEn);
      }
      return buf.toString().trim();
    }

    if (mode == TutorPedagogyMode.hint) {
      buf.writeln('**Conceptual Hint:** ${entry.summaryEn}');
      if (entry.formulas.isNotEmpty) {
        buf.writeln('\nKey Formula: `${entry.formulas.first.expression}`');
      }
      return buf.toString().trim();
    }

    switch (language) {
      case TutorLanguage.tamil:
        buf.writeln(entry.explanationTa.isNotEmpty ? entry.explanationTa : entry.explanationEn);
      case TutorLanguage.tanglish:
        buf.writeln(entry.explanationTanglish.isNotEmpty ? entry.explanationTanglish : entry.explanationEn);
      case TutorLanguage.english:
        buf.writeln(mode == TutorPedagogyMode.beginner ? entry.summaryEn : entry.explanationEn);
    }

    if (entry.formulas.isNotEmpty) {
      final f = entry.formulas.first;
      buf.writeln('\n**Equation:** `${f.expression}`');
      if (mode == TutorPedagogyMode.advanced || mode == TutorPedagogyMode.stepByStep) {
        buf.writeln('- *Variables:* ${f.variables}');
        buf.writeln('- *Assumptions:* ${f.assumptions}');
      }
    }

    if ((mode == TutorPedagogyMode.stepByStep || mode == TutorPedagogyMode.standard) &&
        entry.stepsEn.isNotEmpty) {
      buf.writeln('\n**Step-by-Step Procedure:**');
      for (final s in entry.stepsEn) {
        buf.writeln('- $s');
      }
    }

    if (entry.workedExample.isNotEmpty) {
      buf.writeln('\n**Worked Example:** ${entry.workedExample}');
    }

    if (deterministicSupplemental != null) {
      buf.writeln('\n$deterministicSupplemental');
    }

    return buf.toString().trim();
  }

  String _formatOutsideKnowledgeBaseMessage(TutorLanguage lang) {
    return switch (lang) {
      TutorLanguage.tamil =>
        'இந்த தலைப்பு எனது இணைப்பற்ற (Offline) RF அறிவுத்தொகுப்பில் இல்லை. தவறான தகவலை நான் உருவாக்க மாட்டேன். Smith Chart, VSWR, Single/Double Stub, L/Pi/T Matching, Microstrip, VNA S2P அல்லது சுற்று கணக்கீடுகள் குறித்து கேளுங்கள்.',
      TutorLanguage.tanglish =>
        'Indha question ennoda offline RF knowledge base-la illa. Naan guess panni thappana answer solla maaten. Smith Chart, VSWR, Single/Double Stub, Pi vs T matching, Microstrip, VNA S2P, illa active circuit calculation pathi kelunga!',
      TutorLanguage.english =>
        'This topic is outside my bundled offline RF knowledge base, and SMITH CHART.IO never fabricates technical facts.\n\n'
            'Try asking about Smith Charts, impedance normalization, Γ / VSWR / Return Loss, open & short circuits, single/double-stub or Pi/T matching, microstrip lines, Touchstone S1P/S2P analysis, active circuit analysis (`Analyze my current circuit`), or answer verification (`Verify my answer VSWR = 2.0`).',
    };
  }

  ({Complex? load, double z0}) _parseInlineImpedanceAndZ0(
    String raw, {
    Complex? fallbackLoad,
    required double fallbackZ0,
  }) {
    final clean = raw.replaceAll('−', '-').replaceAll('Ω', ' ');
    double z0 = fallbackZ0;
    final z0Match = RegExp(r'(?:z_?0|zo|reference)\s*(?:=|is)?\s*([0-9]+(?:\.[0-9]+)?)', caseSensitive: false).firstMatch(clean);
    if (z0Match != null) {
      final v = double.tryParse(z0Match.group(1) ?? '');
      if (v != null && v > 0) z0 = v;
    }

    final zComplexMatch = RegExp(
      r'(?:z_?l|z|load)\s*(?:=|is)?\s*([0-9]+(?:\.[0-9]+)?)\s*([+-])\s*j\s*([0-9]+(?:\.[0-9]+)?)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (zComplexMatch != null) {
      final r = double.tryParse(zComplexMatch.group(1) ?? '');
      final sign = zComplexMatch.group(2) == '-' ? -1.0 : 1.0;
      final x = double.tryParse(zComplexMatch.group(3) ?? '');
      if (r != null && x != null) {
        return (load: Complex(r, sign * x), z0: z0);
      }
    }

    final zRealMatch = RegExp(
      r'(?:z_?l|load)\s*(?:=|is)\s*([0-9]+(?:\.[0-9]+)?)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (zRealMatch != null) {
      final r = double.tryParse(zRealMatch.group(1) ?? '');
      if (r != null) return (load: Complex(r, 0.0), z0: z0);
    }

    return (load: fallbackLoad, z0: z0);
  }
}
