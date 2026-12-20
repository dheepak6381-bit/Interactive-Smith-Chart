import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

class RfFormulaReference {
  final String expression;
  final String variables;
  final String units;
  final String assumptions;
  final String provenance;

  const RfFormulaReference({
    required this.expression,
    required this.variables,
    required this.units,
    required this.assumptions,
    required this.provenance,
  });

  factory RfFormulaReference.fromJson(Map<String, dynamic> json) {
    return RfFormulaReference(
      expression: (json['expression'] as String?) ?? '',
      variables: (json['variables'] as String?) ?? '',
      units: (json['units'] as String?) ?? '',
      assumptions: (json['assumptions'] as String?) ?? '',
      provenance: (json['provenance'] as String?) ?? '',
    );
  }
}

class RfVivaItem {
  final String question;
  final String answer;

  const RfVivaItem({required this.question, required this.answer});

  factory RfVivaItem.fromJson(Map<String, dynamic> json) {
    return RfVivaItem(
      question: (json['question'] as String?) ?? '',
      answer: (json['answer'] as String?) ?? '',
    );
  }
}

class RfKnowledgeEntry {
  final String id;
  final String topic;
  final String category;
  final List<String> keywords;
  final List<String> synonyms;
  final List<RfFormulaReference> formulas;
  final String summaryEn;
  final String explanationEn;
  final String explanationTa;
  final String explanationTanglish;
  final List<String> stepsEn;
  final String workedExample;
  final List<RfVivaItem> vivaQa;
  final int? recommendedExperimentId;
  final List<String> references;

  const RfKnowledgeEntry({
    required this.id,
    required this.topic,
    required this.category,
    required this.keywords,
    required this.synonyms,
    required this.formulas,
    required this.summaryEn,
    required this.explanationEn,
    required this.explanationTa,
    required this.explanationTanglish,
    required this.stepsEn,
    required this.workedExample,
    required this.vivaQa,
    required this.recommendedExperimentId,
    required this.references,
  });

  factory RfKnowledgeEntry.fromJson(Map<String, dynamic> json) {
    return RfKnowledgeEntry(
      id: (json['id'] as String?) ?? '',
      topic: (json['topic'] as String?) ?? '',
      category: (json['category'] as String?) ?? '',
      keywords: List<String>.from(json['keywords'] as List? ?? const []),
      synonyms: List<String>.from(json['synonyms'] as List? ?? const []),
      formulas: (json['formulas'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RfFormulaReference.fromJson)
          .toList(),
      summaryEn: (json['summary_en'] as String?) ?? '',
      explanationEn: (json['explanation_en'] as String?) ?? '',
      explanationTa: (json['explanation_ta'] as String?) ?? '',
      explanationTanglish: (json['explanation_tanglish'] as String?) ?? '',
      stepsEn: List<String>.from(json['steps_en'] as List? ?? const []),
      workedExample: (json['worked_example'] as String?) ?? '',
      vivaQa: (json['viva_qa'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RfVivaItem.fromJson)
          .toList(),
      recommendedExperimentId: (json['recommended_experiment_id'] as num?)?.toInt(),
      references: List<String>.from(json['references'] as List? ?? const []),
    );
  }
}

class RfKnowledgeSearchHit {
  final RfKnowledgeEntry entry;
  final int score;

  const RfKnowledgeSearchHit({required this.entry, required this.score});
}

/// Bundled local RF engineering knowledge base loader & full-text/synonym search engine.
class RfKnowledgeRepository {
  static const String assetPath = 'assets/data/rf_knowledge_base.json';
  static RfKnowledgeRepository? _cached;

  final int schemaVersion;
  final String engineVersion;
  final List<RfKnowledgeEntry> topics;

  const RfKnowledgeRepository({
    required this.schemaVersion,
    required this.engineVersion,
    required this.topics,
  });

  factory RfKnowledgeRepository.fromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final rawTopics = decoded['topics'] as List? ?? const [];
    return RfKnowledgeRepository(
      schemaVersion: (decoded['schemaVersion'] as num?)?.toInt() ?? 1,
      engineVersion: (decoded['engineVersion'] as String?) ?? '3.0.0',
      topics: rawTopics
          .whereType<Map<String, dynamic>>()
          .map(RfKnowledgeEntry.fromJson)
          .toList(growable: false),
    );
  }

  static Future<RfKnowledgeRepository> loadBundled() async {
    if (_cached != null) return _cached!;
    final raw = await rootBundle.loadString(assetPath);
    _cached = RfKnowledgeRepository.fromJsonString(raw);
    return _cached!;
  }

  static void clearCacheForTest() {
    _cached = null;
  }

  /// Synonym & conceptual normalization table for resilient offline search.
  static const Map<String, List<String>> _synonymGroups = {
    'smith': ['smith chart', 'bilinear', 'mobius', 'r circle', 'x arc'],
    'normalize': ['normalization', 'z = z/z0', 'y = 1/z', 'admittance'],
    'gamma': ['reflection coefficient', 'vswr', 'return loss', 's11', 'mismatch'],
    'vswr': ['swr', 'standing wave', 'reflection', 'return loss', 'mismatch'],
    'single': ['single stub', 'shunt stub', 'g=1'],
    'double': ['double stub', 'forbidden region', 'rotated g=1', 'spacing'],
    'quarter': ['quarter wave', 'quarter-wave', 'lambda/4', 'transformer'],
    'pi': ['pi network', 't network', 'l network', 'compare pi and t', 'q factor'],
    'wtg': ['wavelength toward generator', 'wtl', 'transmission line', 'rotation'],
    's2p': ['s2p', 's1p', 'touchstone', 'vna', 'abcd', 'z matrix', 'y matrix'],
    'microstrip': ['microstrip', 'pcb', 'substrate', 'fr4', 'rogers', 'epsilon_eff'],
    'antenna': ['antenna', 'dipole', 'patch', 'radiation', '2.4 ghz'],
    'viva': ['viva', 'experiment', 'virtual lab', 'oral', 'procedure'],
    'bandwidth': ['bandwidth', 'frequency sweep', 'broadband', 'passband'],
    'open': ['open circuit', 'short circuit', 'purely reactive', 'singularity'],
    'short': ['short circuit', 'open circuit', 'purely reactive', 'singularity'],
  };

  static const Set<String> _stopWords = {
    'the', 'is', 'are', 'was', 'on', 'in', 'at', 'to', 'of', 'for', 'with',
    'what', 'why', 'how', 'when', 'where', 'who', 'can', 'you', 'me', 'my',
    'and', 'or', 'this', 'that', 'these', 'those', 'next', 'about', 'tell',
    'give', 'show', 'explain', 'define', 'please', 'from', 'into',
  };

  List<RfKnowledgeSearchHit> search(String query, {int limit = 3}) {
    final normalizedQuery = _normalizeText(query);
    if (normalizedQuery.isEmpty) return const [];

    final tokens = normalizedQuery
        .split(' ')
        .where((t) => t.length >= 3 && !_stopWords.contains(t))
        .toSet();
    final expandedTokens = <String>{...tokens};
    for (final t in tokens) {
      final synonyms = _synonymGroups[t];
      if (synonyms != null) {
        expandedTokens.addAll(synonyms);
      }
    }

    if (expandedTokens.isEmpty) return const [];

    final hits = <RfKnowledgeSearchHit>[];
    for (final entry in topics) {
      int score = 0;
      final topicLower = _normalizeText(entry.topic);
      final summaryLower = _normalizeText(entry.summaryEn);
      final bodyLower = _normalizeText(entry.explanationEn);

      // Exact phrase matches on keywords & synonyms get highest weight.
      for (final kw in entry.keywords) {
        final k = _normalizeText(kw);
        if (k.isNotEmpty && _containsWordOrPhrase(normalizedQuery, k)) {
          score += k.contains(' ') ? 30 : 18;
        }
      }
      for (final syn in entry.synonyms) {
        final s = _normalizeText(syn);
        if (s.isNotEmpty && _containsWordOrPhrase(normalizedQuery, s)) {
          score += s.contains(' ') ? 24 : 14;
        }
      }

      if (_containsWordOrPhrase(normalizedQuery, topicLower)) score += 35;

      for (final token in expandedTokens) {
        if (_containsWordOrPhrase(topicLower, token)) score += 10;
        if (entry.keywords.any((k) => _containsWordOrPhrase(_normalizeText(k), token))) score += 8;
        if (entry.synonyms.any((s) => _containsWordOrPhrase(_normalizeText(s), token))) score += 6;
        if (_containsWordOrPhrase(summaryLower, token)) score += 4;
        if (_containsWordOrPhrase(bodyLower, token)) score += 2;
      }

      if (score >= 10) {
        hits.add(RfKnowledgeSearchHit(entry: entry, score: score));
      }
    }

    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits.take(limit).toList(growable: false);
  }

  static bool _containsWordOrPhrase(String text, String phrase) {
    if (phrase.isEmpty || text.isEmpty) return false;
    final pattern = RegExp(r'(^|\s)' + RegExp.escape(phrase) + r'(\s|$)');
    return pattern.hasMatch(text);
  }

  static String _normalizeText(String raw) {
    return raw
        .toLowerCase()
        .replaceAll('−', '-')
        .replaceAll(RegExp(r'[^a-z0-9\u0b80-\u0bff\s=/+.-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
