import 'package:flutter/material.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';

/// Voice Interaction Page - Voice control interface
class VoiceInteractionPage extends StatefulWidget {
  const VoiceInteractionPage({super.key});

  @override
  State<VoiceInteractionPage> createState() => _VoiceInteractionPageState();
}

class _VoiceInteractionPageState extends State<VoiceInteractionPage>
    with TickerProviderStateMixin {
  bool _isRecording = false;
  String _transcript = '';
  String _response = '';
  double _audioLevel = 0.0;
  late AnimationController _pulseController;
  late AnimationController _waveformController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _waveformController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _waveformController.dispose();
    super.dispose();
  }

  void _toggleRecording() {
    setState(() {
      _isRecording = !_isRecording;
      if (_isRecording) {
        _transcript = '';
        _response = '';
        _pulseController.repeat(reverse: true);
        _simulateRecording();
      } else {
        _pulseController.stop();
      }
    });
  }

  void _simulateRecording() {
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _isRecording) {
        setState(() {
          _transcript = 'Where are the best restaurants nearby?';
          _audioLevel = 0.8;
        });

        Future.delayed(const Duration(seconds: 1), () {
          if (mounted && _isRecording) {
            setState(() {
              _isRecording = false;
              _pulseController.stop();
              _response =
                  'I found 5 excellent restaurants within 500 meters. The Italian restaurant has the highest rating with 4.8 stars.';
            });
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
            // Recording Status
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _isRecording
                                ? AppColors.error
                                : AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isRecording ? 'Recording...' : 'Ready to listen',
                          style: TextStyles.body1.copyWith(
                            color: _isRecording
                                ? AppColors.error
                                : AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Microphone Button
            ScaleTransition(
              scale: Tween<double>(begin: 1.0, end: 1.1)
                  .animate(_pulseController),
              child: GestureDetector(
                onTap: _toggleRecording,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isRecording
                        ? AppColors.error
                        : AppColors.primary,
                    boxShadow: [
                      BoxShadow(
                        color: _isRecording
                            ? AppColors.error.withOpacity(0.3)
                            : AppColors.primary.withOpacity(0.3),
                        blurRadius: 16,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isRecording ? Icons.mic : Icons.mic_none,
                    size: 48,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Waveform visualization
            if (_isRecording)
              Column(
                children: [
                  Text(
                    'Listening...',
                    style: TextStyles.body2,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 60,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: List.generate(
                        10,
                        (index) {
                          return ScaleTransition(
                            scale: Tween<double>(begin: 0.3, end: 1.0)
                                .animate(Tween<double>(
                              begin: (index * 0.1) % 1.0,
                              end: ((index * 0.1) + 0.3) % 1.0,
                            ).animate(_waveformController)),
                            alignment: Alignment.center,
                            child: Container(
                              width: 4,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              height: 40,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),

            // Transcript
            if (_transcript.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'You said:',
                    style: TextStyles.headline5,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _transcript,
                      style: TextStyles.body2,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),

            // Response
            if (_response.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Assistant Response:',
                    style: TextStyles.headline5,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.success.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.success.withOpacity(0.3),
                      ),
                    ),
                    child: Text(
                      _response,
                      style: TextStyles.body2,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Play'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _transcript = '';
                        _response = '';
                        _audioLevel = 0.0;
                      });
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Clear'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 32),

            // Suggestions
            Text(
              'Try saying:',
              style: TextStyles.headline5,
            ),
            const SizedBox(height: 12),
            Column(
              children: [
                _buildSuggestion('Show nearby attractions'),
                _buildSuggestion('What\'s the weather like?'),
                _buildSuggestion('Find vegetarian restaurants'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestion(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.assistant, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyles.body2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
