import 'package:ethan_utils/ethan_utils.dart';

/// [worse] reads "Down": where things are now, not a judgement.
enum AnswerVerdict({final String? _sentenceLabel}) {
  better(),
  steady(),
  worse(sentenceLabel: 'Down'),
  notEnoughYet(sentenceLabel: 'Not enough yet');

  String get label => _sentenceLabel ?? nameAsCapitalizedWords;
}

/// An answer on Progress that gives a verdict, with its evidence on the
/// subclass.
abstract class const ProgressAnswer({
  required final AnswerVerdict verdict,

  /// One plain sentence.
  required final String sentence,
}) {
  /// Fewer data points than this in either 4 weeks says too little.
  static const fewestPointsPerWindow = 3;

  String get title;
}
