// lib/src/features/nfc/presentation/profile/shared/voice_text_area.dart

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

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
  String _resolvedEsLocale = 'es_CO';
  String _resolvedEnLocale = 'en_US';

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

  static String _pickLocale(
    List<stt.LocaleName> locales,
    String langPrefix,
    String preferred,
  ) {
    if (locales.isEmpty) return preferred;
    final normalizedPreferred = preferred.toLowerCase().replaceAll('-', '_');
    for (final l in locales) {
      if (l.localeId.toLowerCase().replaceAll('-', '_') ==
          normalizedPreferred) {
        return l.localeId;
      }
    }
    for (final l in locales) {
      final norm = l.localeId.toLowerCase().replaceAll('-', '_');
      if (norm == langPrefix || norm.startsWith('${langPrefix}_')) {
        return l.localeId;
      }
    }
    return preferred;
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
          if (!mounted) return;
          final wasListening = _isListening;
          setState(() => _isListening = false);
          _pulseCtrl.stop();
          if (wasListening) {
            final s = AppStrings.of(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  !_usesNetworkRecognition
                      ? s.dictationOfflineLanguageHint
                      : s.dictationUnavailableHint,
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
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
      if (available) {
        try {
          final locales = await _speech.locales();
          _resolvedEsLocale = _pickLocale(locales, 'es', 'es_CO');
          _resolvedEnLocale = _pickLocale(locales, 'en', 'en_US');
        } catch (_) {
          // Mantiene 'es_CO' / 'en_US' si locales() no está disponible en pruebas.
        }
      }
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

  Future<bool> _confirmNetworkRecognition(AppStrings s) async {
    final bool? accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.dictationNetworkNoticeTitle),
        content: Text(s.dictationNetworkNoticeBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.continueBtn),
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
          content: Text(s.dictationUnavailableHint),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_usesNetworkRecognition && !_networkConsentAccepted) {
      final confirmed = await _confirmNetworkRecognition(s);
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
      localeId: isEs ? _resolvedEsLocale : _resolvedEnLocale,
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
            final bool showMic = isOnline || !_usesNetworkRecognition;
            final bool showOfflinePackNote =
                !isOnline &&
                _usesNetworkRecognition &&
                !_isWeb &&
                defaultTargetPlatform == TargetPlatform.android;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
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
                            bottom: showMic ? 44 : 12,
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
                    if (showMic)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Semantics(
                          button: true,
                          label: _isListening
                              ? s.dictationStopLabel
                              : s.dictationStartLabel,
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
                ),
                if (showOfflinePackNote)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      s.dictationOfflineLanguageHint,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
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
                  s.dictationListeningHint,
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
