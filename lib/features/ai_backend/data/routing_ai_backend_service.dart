import '../../../core/errors/app_failure.dart';
import '../domain/ai_backend_service.dart';
import '../domain/ai_models.dart';
import 'cloudflare_ai_backend_service.dart';
import 'groq_ai_backend_service.dart';

/// Routes optional AI requests strictly between:
/// 1. The configured Cloudflare Worker proxy (`AI_ENABLED=true` + URL), or
/// 2. The learner's explicitly configured Groq API key (`byokGroq`).
///
/// Throws [AiUnavailableFailure] immediately with zero network calls when
/// neither is active.
class RoutingAiBackendService implements AiBackendService {
  RoutingAiBackendService({
    required this.mode,
    required this.workerService,
    required this.groqService,
  });

  final AiConnectionMode mode;
  final CloudflareAiBackendService workerService;
  final GroqAiBackendService groqService;

  @override
  bool get isEnabled => mode != AiConnectionMode.disabled;

  AiBackendService _active() => switch (mode) {
    AiConnectionMode.workerBackend => workerService,
    AiConnectionMode.byokGroq => groqService,
    AiConnectionMode.disabled => throw const AiUnavailableFailure(
      kAiDisabledUserMessage,
    ),
  };

  @override
  Future<EvaluateSpeakingResponse> evaluateSpeakingResponse(
    EvaluateSpeakingRequest request,
  ) async => _active().evaluateSpeakingResponse(request);

  @override
  Future<StartRoleplayResponse> startRoleplaySession(
    StartRoleplayRequest request,
  ) async => _active().startRoleplaySession(request);

  @override
  Future<ContinueRoleplayResponse> continueRoleplaySession(
    ContinueRoleplayRequest request,
  ) async => _active().continueRoleplaySession(request);

  @override
  Future<CompleteRoleplayResponse> completeRoleplaySession(
    CompleteRoleplayRequest request,
  ) async => _active().completeRoleplaySession(request);
}
