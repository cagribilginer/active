import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';
import 'package:active/features/voice/presentation/widgets/hold_to_talk_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Voice Interaction Page
///
/// Connects the [HoldToTalkButton] to [VoiceControllerNotifier] and renders
/// live interim + finalized transcripts streamed from Deepgram.
///
/// UX flow:
///   1. Press & hold the mic button  → state transitions to VoiceStateListening.
///   2. Speak                         → interim text appears in real-time.
///   3. Release                       → state transitions to VoiceStateTranscribed.
///   4. Final transcript is displayed and can be forwarded to the AI layer.
class VoiceInteractionPage extends ConsumerStatefulWidget {
  const VoiceInteractionPage({super.key});

  @override
  ConsumerState<VoiceInteractionPage> createState() =>
      _VoiceInteractionPageState();
}

class _VoiceInteractionPageState extends ConsumerState<VoiceInteractionPage>
    with TickerProviderStateMixin {
  late final AnimationController _waveformController;

  @override
  void initState() {
    super.initState();
    _waveformController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _waveformController.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Gesture callbacks
  // -------------------------------------------------------------------------

  void _onHoldStart() {
    ref.read(voiceControllerNotifierProvider.notifier).startHoldToTalk();
  }

  void _onHoldEnd() {
    ref.read(voiceControllerNotifierProvider.notifier).stopHoldToTalk();
  }

  void _onClear() {
    ref.read(voiceControllerNotifierProvider.notifier).reset();
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final voiceState = ref.watch(voiceControllerNotifierProvider);

    final isListening = voiceState is VoiceStateListening;
    final isProcessing = voiceState is VoiceStateProcessing;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Voice Assistant'),
            SizedBox(height: 2),
            Text(
              'Multimodal Interaction',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            _StatusCard(state: voiceState),
            const SizedBox(height: 32),

            // Hold-to-talk button — disabled while Deepgram processes audio
            HoldToTalkButton(
              isListening: isListening,
              onHoldStart: isProcessing ? () {} : _onHoldStart,
              onHoldEnd: isProcessing ? () {} : _onHoldEnd,
            ),

            const SizedBox(height: 12),
            Text(
              isListening
                  ? 'Release to stop'
                  : isProcessing
                      ? 'Transcribing…'
                      : 'Press & hold to talk',
              style: TextStyles.body2,
            ),

            const SizedBox(height: 32),

            // Waveform bars — shown only while listening
            if (isListening) _WaveformBars(controller: _waveformController),

            // Live interim transcript
            if (voiceState is VoiceStateListening)
              _InterimTranscript(state: voiceState),

            // Processing spinner (web batch path: audio sent, awaiting response)
            if (isProcessing) const _ProcessingCard(),

            // Final transcript card
            if (voiceState is VoiceStateTranscribed)
              _TranscriptCard(text: voiceState.transcript.text),

            // Error card
            if (voiceState is VoiceStateError)
              _ErrorCard(message: voiceState.message),

            const SizedBox(height: 24),

            // Action row
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _onClear,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Clear'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 32),
            _Suggestions(onSuggestionTap: (_) {}),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Private sub-widgets
// ---------------------------------------------------------------------------

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.state});
  final VoiceState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      VoiceStateListening() => ('Recording…', AppColors.error),
      VoiceStateProcessing() => ('Transcribing…', AppColors.primary),
      VoiceStateTranscribed() => ('Transcription complete', AppColors.success),
      VoiceStateError() => ('Error', AppColors.error),
      VoiceStateIdle() => ('Ready to listen', AppColors.success),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration:
                  BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyles.body1.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaveformBars extends StatelessWidget {
  const _WaveformBars({required this.controller});
  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(12, (i) {
          final begin = (i * 0.083) % 1.0;
          final end = (begin + 0.4).clamp(0.0, 1.0);
          return ScaleTransition(
            alignment: Alignment.center,
            scale: Tween<double>(begin: 0.3, end: 1.0).animate(
              Tween<double>(begin: begin, end: end).animate(controller),
            ),
            child: Container(
              width: 4,
              height: 40,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _InterimTranscript extends StatelessWidget {
  const _InterimTranscript({required this.state});
  final VoiceStateListening state;

  @override
  Widget build(BuildContext context) {
    final displayText =
        '${state.finalText} ${state.interimText}'.trim();
    if (displayText.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.primaryLight.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          displayText,
          style: TextStyles.body2.copyWith(
            color: AppColors.primary,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}

class _TranscriptCard extends StatelessWidget {
  const _TranscriptCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('You said:', style: TextStyles.headline5),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(text, style: TextStyles.body2),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Text(
        'Error: $message',
        style: TextStyles.body2.copyWith(color: AppColors.error),
      ),
    );
  }
}

class _ProcessingCard extends StatelessWidget {
  const _ProcessingCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
          const SizedBox(height: 16),
          Text(
            'Sending to Deepgram…',
            style: TextStyles.body2.copyWith(color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.onSuggestionTap});
  final ValueChanged<String> onSuggestionTap;

  static const _items = [
    'Show nearby attractions',
    "What's the weather like?",
    'Find vegetarian restaurants',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Try saying:', style: TextStyles.headline5),
        const SizedBox(height: 12),
        ..._items.map(
          (text) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => onSuggestionTap(text),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.assistant, size: 18),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(text, style: TextStyles.body2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
