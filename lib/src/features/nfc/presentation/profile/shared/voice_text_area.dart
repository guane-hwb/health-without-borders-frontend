// lib/src/features/nfc/presentation/profile/shared/voice_text_area.dart

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter/services.dart';

import '../../../../../core/di/app_scope.dart';
import '../../../../../core/i18n/app_strings.dart';
import '../../../../../design/tokens/app_colors.dart';

class VoiceTextArea extends StatefulWidget {
  const VoiceTextArea({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.maxLines = 3,
    required this.onChanged,
    this.speech,
    @visibleForTesting this.isWebOverride,
  });

  static const MethodChannel speechCapabilityChannel = MethodChannel(
    'hwb/speech_capability',
  );

  final String label;
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final ValueChanged<String> onChanged;
  final stt.SpeechToText? speech;
  final bool? isWebOverride;

  @override
  State<VoiceTextArea> createState() => _VoiceTextAreaState();

  @visibleForTesting
  static void resetNetworkConsentForTesting() {
    _VoiceTextAreaState._networkConsentAccepted = false;
  }
}

class _VoiceTextAreaState extends State<VoiceTextArea>
    with SingleTickerProviderStateMixin {
  late final stt.SpeechToText _speech;
  bool _isListening = false;
  bool _speechAvailable = false;
  bool _usesNetworkRecognition = false;
  static bool _networkConsentAccepted = false;
  String _baseText = '';

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  bool get _isWeb => widget.isWebOverride ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    _speech = widget.speech ?? stt.SpeechToText();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _pulseAnim = Tween<double>(begin: 0.4, end: 1.0).animate(_pulseCtrl);

    _initSpeech();
  }

  Future<void> _initSpeech() async {
    if (defaultTargetPlatform == TargetPlatform.macOS && !_isWeb) {
      if (mounted) setState(() => _speechAvailable = false);
      return;
    }

    bool usesNetwork = _isWeb;
    if (!_isWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final bool? onDeviceAvailable = await VoiceTextArea
            .speechCapabilityChannel
            .invokeMethod<bool>('isOnDeviceRecognitionAvailable');
        usesNetwork = onDeviceAvailable != true;
      } catch (_) {
        usesNetwork = true;
      }
    }

    try {
      final available = await _speech.initialize(
        onError: (_) {
          if (mounted) {
            setState(() => _isListening = false);
            _pulseCtrl.stop();
          }
        },
        onStatus: (status) {
          if (status == stt.SpeechToText.doneStatus ||
              status == stt.SpeechToText.notListeningStatus) {
            if (mounted) {
              setState(() => _isListening = false);
              _pulseCtrl.stop();
            }
          }
        },
      );
      if (mounted) {
        setState(() {
          _usesNetworkRecognition = usesNetwork;
          _speechAvailable = available;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _speechAvailable = false);
      }
    }
  }

  Future<bool> _confirmNetworkRecognition(bool isEs) async {
    final bool? accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isEs ? 'Aviso sobre dictado por voz' : 'Voice dictation notice',
        ),
        content: Text(
          isEs
              ? 'En este equipo, el dictado usa internet para convertir su voz en texto. Para proteger la privacidad del paciente, dicte solo los síntomas o notas clínicas y evite mencionar nombres, documentos o teléfonos.'
              : 'On this device, dictation uses the internet to turn your voice into text. To protect patient privacy, dictate only symptoms or clinical notes and avoid mentioning names, ID numbers, or phone numbers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isEs ? 'Cancelar' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isEs ? 'Continuar' : 'Continue'),
          ),
        ],
      ),
    );
    return accepted == true;
  }

  Future<void> _toggleListening() async {
    final s = AppStrings.of(context);
    final isEs = s.isEs;

    if (_isListening) {
      await _speech.stop();
      if (mounted) {
        setState(() => _isListening = false);
        _pulseCtrl.stop();
      }
      return;
    }

    if (!_speechAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEs ? 'Micrófono no disponible' : 'Microphone not available',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_usesNetworkRecognition && !_networkConsentAccepted) {
      final confirmed = await _confirmNetworkRecognition(isEs);
      if (!confirmed || !mounted) return;
      _networkConsentAccepted = true;
    }

    _baseText = widget.controller.text;
    if (_baseText.isNotEmpty && !_baseText.endsWith(' ')) {
      _baseText += ' ';
    }

    setState(() => _isListening = true);
    unawaited(_pulseCtrl.repeat(reverse: true));

    await _speech.listen(
      localeId: isEs ? 'es_CO' : 'en_US',
      listenOptions: stt.SpeechListenOptions(
        cancelOnError: true,
        partialResults: true,
        onDevice: !_usesNetworkRecognition,
      ),
      onResult: (result) {
        if (!mounted) return;
        final recognized = result.recognizedWords;
        setState(() {
          widget.controller.text = _baseText + recognized;
          widget.controller.selection = TextSelection.fromPosition(
            TextPosition(offset: widget.controller.text.length),
          );
        });
        widget.onChanged(widget.controller.text);

        if (result.finalResult) {
          _baseText = widget.controller.text;
          if (mounted) {
            setState(() => _isListening = false);
            _pulseCtrl.stop();
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _speech.cancel();
    _speech.stop();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isEs = s.isEs;
    final isOnlineNotifier = AppScope.of(context).syncEngine.isOnline;
    final cleanLabel = widget.label.replaceAll('*', '').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 6),
        ValueListenableBuilder<bool>(
          valueListenable: isOnlineNotifier,
          builder: (context, isOnline, _) {
            return Stack(
              children: [
                Semantics(
                  label: cleanLabel,
                  child: TextField(
                    controller: widget.controller,
                    maxLines: widget.maxLines,
                    style: const TextStyle(fontSize: 14),
                    onChanged: widget.onChanged,
                    decoration: InputDecoration(
                      hintText: widget.hint,
                      hintStyle: const TextStyle(
                        fontSize: 12,
                        color: AppColors.disabled,
                      ),
                      contentPadding: EdgeInsets.only(
                        left: 12,
                        right: 12,
                        top: 12,
                        bottom: isOnline ? 44 : 12,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: _isListening
                              ? AppColors.primary
                              : AppColors.divider,
                          width: _isListening ? 2 : 1.5,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
                if (isOnline)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Semantics(
                      button: true,
                      label: _isListening
                          ? (isEs ? 'Detener dictado' : 'Stop dictation')
                          : (isEs ? 'Dictar por voz' : 'Voice dictation'),
                      child: GestureDetector(
                        onTap: _toggleListening,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: _isListening
                                ? AppColors.primary
                                : AppColors.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            _isListening
                                ? Icons.stop_rounded
                                : Icons.mic_none_rounded,
                            size: 18,
                            color: _isListening
                                ? AppColors.white
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (_isListening)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Row(
              children: [
                FadeTransition(
                  opacity: _pulseAnim,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  isEs
                      ? 'Escuchando... toque el micrófono para detener'
                      : 'Listening... tap microphone to stop',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
