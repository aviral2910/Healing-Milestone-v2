import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/awareness_providers.dart';
import '../../data/awareness_readiness.dart';
import '../../data/awareness_strings.dart';
import '../../domain/emergency_guide_model.dart';
import '../widgets/badge_unlock_celebration.dart';

class EmergencyQuizScreen extends ConsumerStatefulWidget {
  final EmergencyGuide guide;

  const EmergencyQuizScreen({super.key, required this.guide});

  @override
  ConsumerState<EmergencyQuizScreen> createState() =>
      _EmergencyQuizScreenState();
}

class _EmergencyQuizScreenState extends ConsumerState<EmergencyQuizScreen> {
  final math.Random _rng = math.Random();
  List<List<int>> _optionPermutations = const [];
  int _currentIndex = 0;
  int? _selectedOption;
  int _correctCount = 0;
  bool _isFinished = false;
  bool _needsSignInToSave = false;

  @override
  void initState() {
    super.initState();
    _initShuffledOptions(_allQuestions);
  }

  List<EmergencyQuizQuestion> get _allQuestions {
    final lang = ref.read(awarenessProvider).language;
    final content = ref.read(awarenessContentProvider);
    return [
      ...widget.guide.quizzes,
      ...content.scienceQuizzesFor(widget.guide.id, lang),
    ];
  }

  void _initShuffledOptions(List<EmergencyQuizQuestion> questions) {
    final perms = <List<int>>[];
    int? prevCorrectPos;

    for (final q in questions) {
      final count = q.options.length;
      final perm = List<int>.generate(count, (i) => i);
      if (count > 1) {
        perm.shuffle(_rng);
        // Avoid repeating the exact same answer slot back-to-back
        if (count >= 3 &&
            prevCorrectPos != null &&
            perm.indexOf(q.correctIndex) == prevCorrectPos) {
          final currentPos = perm.indexOf(q.correctIndex);
          final candidates = [
            for (int i = 0; i < count; i++)
              if (i != currentPos) i,
          ];
          final swapPos = candidates[_rng.nextInt(candidates.length)];
          final tmp = perm[currentPos];
          perm[currentPos] = perm[swapPos];
          perm[swapPos] = tmp;
        }
      }
      prevCorrectPos = perm.indexOf(q.correctIndex);
      perms.add(perm);
    }
    _optionPermutations = perms;
  }

  List<int> _permutationFor(int questionIndex, EmergencyQuizQuestion q) {
    if (questionIndex < _optionPermutations.length &&
        _optionPermutations[questionIndex].length == q.options.length) {
      return _optionPermutations[questionIndex];
    }
    return List<int>.generate(q.options.length, (i) => i);
  }

  void _selectOption(int displayIndex) {
    if (_selectedOption != null) return;
    final question = _allQuestions[_currentIndex];
    final perm = _permutationFor(_currentIndex, question);
    final originalIndex = perm[displayIndex];
    setState(() {
      _selectedOption = displayIndex;
      if (originalIndex == question.correctIndex) {
        _correctCount++;
      }
    });
  }

  Future<void> _nextQuestion() async {
    final questions = _allQuestions;
    if (_currentIndex < questions.length - 1) {
      setState(() {
        _currentIndex++;
        _selectedOption = null;
      });
    } else {
      final passedAll = _correctCount == questions.length;
      bool needsSignIn = false;
      ReadinessBadge? newlyUnlockedBadge;
      if (passedAll) {
        final beforeCompleted = ref.read(awarenessProvider).completedGuideIds;
        final previouslyUnlockedIds = readinessBadges
            .where((b) => b.isUnlocked(beforeCompleted))
            .map((b) => b.id)
            .toSet();
        final saved = await ref
            .read(awarenessProvider.notifier)
            .markGuideCompleted(
              widget.guide.id,
              score: _correctCount,
              totalQuestions: questions.length,
            );
        needsSignIn = !saved;
        if (saved) {
          final afterCompleted = ref.read(awarenessProvider).completedGuideIds;
          newlyUnlockedBadge = readinessBadges
              .cast<ReadinessBadge?>()
              .firstWhere(
                (b) =>
                    !previouslyUnlockedIds.contains(b!.id) &&
                    b.isUnlocked(afterCompleted),
                orElse: () => null,
              );
        }
      }
      if (!mounted) return;
      setState(() {
        _isFinished = true;
        _needsSignInToSave = needsSignIn;
      });
      if (newlyUnlockedBadge != null) {
        final state = ref.read(awarenessProvider);
        final totalGuides = ref
            .read(awarenessContentProvider)
            .guidesFor(state.language)
            .length;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          BadgeUnlockCelebration.show(
            context,
            badge: newlyUnlockedBadge!,
            language: state.language,
            completedGuides: state.completedGuideIds.length,
            totalGuides: totalGuides,
          );
        });
      }
    }
  }

  void _retryQuiz() {
    _initShuffledOptions(_allQuestions);
    setState(() {
      _currentIndex = 0;
      _selectedOption = null;
      _correctCount = 0;
      _isFinished = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final lang = ref.watch(awarenessProvider).language;
    final content = ref.watch(awarenessContentProvider);
    final questions = [
      ...widget.guide.quizzes,
      ...content.scienceQuizzesFor(widget.guide.id, lang),
    ];
    final total = questions.length;
    final s = AwarenessStrings(lang);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.testTitle(widget.guide.title)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: _isFinished
              ? _buildResultView(theme, primary, total, s)
              : _buildQuestionView(theme, primary, questions, s),
        ),
      ),
    );
  }

  Widget _buildQuestionView(
    ThemeData theme,
    Color primary,
    List<EmergencyQuizQuestion> questions,
    AwarenessStrings s,
  ) {
    final total = questions.length;
    final question = questions[_currentIndex];
    final hasAnswered = _selectedOption != null;
    final isLast = _currentIndex == total - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              s.questionOf(_currentIndex + 1, total),
              style: theme.textTheme.labelSmall?.copyWith(
                color: primary,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              s.scoreLabel(_correctCount, total),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (_currentIndex + 1) / total,
            minHeight: 4,
            backgroundColor: theme.dividerColor,
            valueColor: AlwaysStoppedAnimation<Color>(primary),
          ),
        ),
        const SizedBox(height: 20),

        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question.question,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 20),
                ...List.generate(
                  _permutationFor(_currentIndex, question).length,
                  (index) {
                  final perm = _permutationFor(_currentIndex, question);
                  final originalIndex = perm[index];
                  final isSelected = _selectedOption == index;
                  final isCorrect = originalIndex == question.correctIndex;
                  final letter = String.fromCharCode(65 + index);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _selectOption(index),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: (hasAnswered && isCorrect)
                              ? primary.withValues(alpha: 0.14)
                              : theme.cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (hasAnswered && isCorrect)
                                ? primary
                                : (hasAnswered && isSelected)
                                    ? theme.colorScheme.error
                                    : theme.dividerColor,
                            width: (hasAnswered && (isCorrect || isSelected))
                                ? 1.5
                                : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: (hasAnswered && isCorrect)
                                    ? primary
                                    : primary.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                letter,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: (hasAnswered && isCorrect)
                                      ? theme.colorScheme.onPrimary
                                      : primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                question.options[originalIndex],
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            if (hasAnswered && isCorrect)
                              Icon(Icons.check_circle, color: primary, size: 20)
                            else if (hasAnswered && isSelected)
                              Icon(
                                Icons.cancel_outlined,
                                color: theme.colorScheme.error,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                if (hasAnswered) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.cardColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: theme.dividerColor),
                    ),
                    child: Text(
                      question.explanation,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.85),
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: theme.colorScheme.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: hasAnswered ? _nextQuestion : null,
            child: Text(
              isLast ? s.seeResults : s.nextQuestion,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultView(
    ThemeData theme,
    Color primary,
    int total,
    AwarenessStrings s,
  ) {
    final passedAll = _correctCount == total;
    final state = ref.watch(awarenessProvider);
    final unlockedBadge = passedAll
        ? readinessBadges.cast<ReadinessBadge?>().firstWhere(
              (b) =>
                  b!.guideIds.contains(widget.guide.id) &&
                  b.isUnlocked(state.completedGuideIds),
              orElse: () => null,
            )
        : null;

    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: passedAll ? primary : theme.dividerColor,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              passedAll ? Icons.verified_rounded : Icons.replay_circle_filled,
              size: 56,
              color: passedAll ? primary : theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              passedAll ? s.passedHeading : s.almostThereHeading,
              style: theme.textTheme.headlineLarge?.copyWith(fontSize: 26),
            ),
            const SizedBox(height: 8),
            Text(
              s.resultScore(_correctCount, total),
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              passedAll ? s.passedDesc : s.failDesc(total),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (unlockedBadge != null) ...[
              const SizedBox(height: 14),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.6, end: 1.0),
                duration: const Duration(milliseconds: 650),
                curve: Curves.elasticOut,
                builder: (context, scale, child) => Transform.scale(
                  scale: scale,
                  child: child,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      final totalGuides = ref
                          .read(awarenessContentProvider)
                          .guidesFor(state.language)
                          .length;
                      BadgeUnlockCelebration.show(
                        context,
                        badge: unlockedBadge,
                        language: state.language,
                        completedGuides: state.completedGuideIds.length,
                        totalGuides: totalGuides,
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(24),
                        border:
                            Border.all(color: primary.withValues(alpha: 0.45)),
                        boxShadow: [
                          BoxShadow(
                            color: primary.withValues(alpha: 0.22),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(unlockedBadge.icon, size: 18, color: primary),
                          const SizedBox(width: 8),
                          Text(
                            state.language == AwarenessLanguage.hi
                                ? 'बैज अनलॉक: ${unlockedBadge.title(state.language)}'
                                : 'Badge Unlocked: ${unlockedBadge.title(state.language)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (passedAll && _needsSignInToSave) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: primary.withValues(alpha: 0.35)),
                ),
                child: Text(
                  state.language == AwarenessLanguage.hi
                      ? 'बैज और प्रगति सहेजने के लिए कृपया अपने खाते में साइन इन करें।'
                      : 'Sign in to your account to save this completion and unlock badges across devices.',
                  style: theme.textTheme.bodySmall?.copyWith(color: primary),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: passedAll ? () => Navigator.pop(context) : _retryQuiz,
                child: Text(
                  passedAll ? s.done : s.retryTest,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (passedAll)
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primary,
                    side: BorderSide(color: primary.withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _retryQuiz,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(s.retakeTest),
                ),
              )
            else
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.reviewSteps),
              ),
          ],
        ),
      ),
    );
  }
}
