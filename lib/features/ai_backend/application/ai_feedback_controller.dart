import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/ai_models.dart';
import 'ai_backend_providers.dart';

enum AiFeedbackStatus { idle, loading, ready, error }

class AiFeedbackState {
  const AiFeedbackState({
    this.status = AiFeedbackStatus.idle,
    this.attemptId,
    this.response,
    this.errorMessage,
    this.isRateLimited = false,
    this.isUnavailable = false,
    this.isAuthRequired = false,
  });

  static const AiFeedbackState idle = AiFeedbackState();

  final AiFeedbackStatus status;
  final String? attemptId;
  final EvaluateSpeakingResponse? response;
  final String? errorMessage;
  final bool isRateLimited;
  final bool isUnavailable;
  final bool isAuthRequired;
}

/// Manages optional on-demand AI speaking feedback for a specific exercise
/// result transcript.
class AiFeedbackController extends Notifier<AiFeedbackState> {
  int _generation = 0;

  @override
  AiFeedbackState build() {
    ref.onDispose(() => _generation++);
    return AiFeedbackState.idle;
  }

  Future<void> requestFeedback(EvaluateSpeakingRequest request) async {
    final transcript = request.transcript.trim();
    if (transcript.isEmpty) {
      state = AiFeedbackState(
        status: AiFeedbackStatus.error,
        attemptId: request.attemptId,
        errorMessage: 'Speak or type a response first to get AI feedback.',
      );
      return;
    }

    final gen = ++_generation;
    state = AiFeedbackState(
      status: AiFeedbackStatus.loading,
      attemptId: request.attemptId,
    );

    try {
      final service = ref.read(aiBackendServiceProvider);
      final result = await service.evaluateSpeakingResponse(request);
      if (!ref.mounted || gen != _generation) return;
      state = AiFeedbackState(
        status: AiFeedbackStatus.ready,
        attemptId: request.attemptId,
        response: result,
      );
    } on AiUnavailableFailure catch (failure) {
      if (!ref.mounted || gen != _generation) return;
      state = AiFeedbackState(
        status: AiFeedbackStatus.error,
        attemptId: request.attemptId,
        errorMessage: failure.message,
        isUnavailable: true,
      );
    } on RateLimitFailure catch (failure) {
      if (!ref.mounted || gen != _generation) return;
      state = AiFeedbackState(
        status: AiFeedbackStatus.error,
        attemptId: request.attemptId,
        errorMessage: failure.message,
        isRateLimited: true,
      );
    } on AuthFailure catch (failure) {
      if (!ref.mounted || gen != _generation) return;
      state = AiFeedbackState(
        status: AiFeedbackStatus.error,
        attemptId: request.attemptId,
        errorMessage: failure.message,
        isAuthRequired: true,
      );
    } on AppFailure catch (failure) {
      if (!ref.mounted || gen != _generation) return;
      state = AiFeedbackState(
        status: AiFeedbackStatus.error,
        attemptId: request.attemptId,
        errorMessage: failure.message,
      );
    } catch (_) {
      if (!ref.mounted || gen != _generation) return;
      state = AiFeedbackState(
        status: AiFeedbackStatus.error,
        attemptId: request.attemptId,
        errorMessage:
            'Could not generate AI feedback right now. Please try again.',
      );
    }
  }

  void reset() {
    _generation++;
    state = AiFeedbackState.idle;
  }
}

final aiFeedbackControllerProvider =
    NotifierProvider<AiFeedbackController, AiFeedbackState>(
      AiFeedbackController.new,
    );
