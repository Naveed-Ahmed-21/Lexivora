import 'ai_models.dart';

/// Abstraction for future AI speaking evaluation and roleplay endpoints hosted
/// on a free-tier Cloudflare Worker.
///
/// The Flutter client must never embed an OpenAI API key.
abstract interface class AiBackendService {
  bool get isEnabled;

  Future<EvaluateSpeakingResponse> evaluateSpeakingResponse(
    EvaluateSpeakingRequest request,
  );

  Future<StartRoleplayResponse> startRoleplaySession(
    StartRoleplayRequest request,
  );

  Future<ContinueRoleplayResponse> continueRoleplaySession(
    ContinueRoleplayRequest request,
  );

  Future<CompleteRoleplayResponse> completeRoleplaySession(
    CompleteRoleplayRequest request,
  );
}
