import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/voice_assistant_service.dart';

class VoiceAssistantModal extends StatefulWidget {
  final ValueChanged<int>? onNavigateTab;

  const VoiceAssistantModal({super.key, this.onNavigateTab});

  static Future<void> show(BuildContext context, {ValueChanged<int>? onNavigateTab}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => VoiceAssistantModal(onNavigateTab: onNavigateTab),
    );
  }

  @override
  State<VoiceAssistantModal> createState() => _VoiceAssistantModalState();
}

class _VoiceAssistantModalState extends State<VoiceAssistantModal>
    with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final VoiceAssistantService _voiceService = VoiceAssistantService.instance;
  
  bool _isProcessing = false;
    String? _spokenResponse;
  String? _displayDetails;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    // Auto start voice listening when sheet opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startVoiceInput();
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _textController.dispose();
    _voiceService.stopListening();
    _voiceService.stopSpeaking();
    super.dispose();
  }

  Future<void> _startVoiceInput() async {
    setState(() {
      
      _spokenResponse = null;
      _displayDetails = null;
    });
    HapticFeedback.mediumImpact();

    await _voiceService.startListening(
      onResult: (text) {
        setState(() {
          
          _textController.text = text;
        });
      },
      onListeningComplete: () {
        if (_textController.text.trim().isNotEmpty) {
          _processQuery(_textController.text.trim());
        }
      },
    );
  }

  Future<void> _processQuery(String text) async {
    if (text.trim().isEmpty) return;
    setState(() {
      _isProcessing = true;
      _voiceService.stopListening();
    });

    final txProvider = context.read<TransactionProvider>();
    final settingsProvider = context.read<SettingsProvider>();

    final response = await _voiceService.processVoiceCommand(
      query: text,
      transactionProvider: txProvider,
      settingsProvider: settingsProvider,
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _spokenResponse = response.spokenText;
        _displayDetails = response.displayDetails;
      });
      HapticFeedback.lightImpact();
      if (response.navigationAction != null) {
        if (response.navigationAction == 'navigate_dashboard') {
          widget.onNavigateTab?.call(0);
        } else if (response.navigationAction == 'navigate_analytics') {
          widget.onNavigateTab?.call(1);
        } else if (response.navigationAction == 'navigate_activity') {
          widget.onNavigateTab?.call(2);
        } else if (response.navigationAction == 'navigate_waste') {
          widget.onNavigateTab?.call(3);
        } else if (response.navigationAction == 'navigate_settings') {
          widget.onNavigateTab?.call(4);
        }
      }

      // Speak the response using Text-To-Speech
      await _voiceService.speak(response.spokenText);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      child: Container(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: bottomInset + 24,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF080C14).withOpacity(0.92) : Colors.white.withOpacity(0.95),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: isDark ? Colors.white.withOpacity(0.12) : Colors.black.withOpacity(0.08),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.6 : 0.15),
              blurRadius: 36,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.mic_rounded, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FinTracker Voice AI',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: isDark ? Colors.white : const Color(0xFF080C14),
                          ),
                        ),
                        Text(
                          'Recall spends, check balance, or log cash',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () {
                        final newLang = _voiceService.currentLocale == 'ta_IN' ? 'en_IN' : 'ta_IN';
                        _voiceService.setLocale(newLang);
                        setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.translate_rounded, size: 14, color: AppTheme.primaryColor),
                            const SizedBox(width: 4),
                            Text(
                              _voiceService.currentLocale == 'ta_IN' ? 'தமிழ்' : 'English',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),

              ],
            ),
            const SizedBox(height: 20),

            // Animated Mic / Sound Wave Pulsing Avatar
            GestureDetector(
              onTap: () {
                if (_voiceService.isListening) {
                  _voiceService.stopListening();
                  setState(() {});
                } else {
                  _startVoiceInput();
                }
              },
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  final scale = _voiceService.isListening
                      ? 1.0 + (_pulseController.value * 0.15)
                      : 1.0;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: _voiceService.isListening
                              ? [const Color(0xFFEF4444), const Color(0xFFF43F5E)]
                              : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (_voiceService.isListening
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF6366F1))
                                .withOpacity(0.4),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Icon(
                        _voiceService.isListening
                            ? Icons.mic_rounded
                            : Icons.mic_none_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _voiceService.isListening
                  ? 'Listening... Speak now'
                  : 'Tap mic to speak or type below',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _voiceService.isListening
                    ? const Color(0xFFEF4444)
                    : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
              ),
            ),
            const SizedBox(height: 16),

            // Assistant Response Card
            if (_isProcessing)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 12),
                    Text('FinTracker AI is analyzing your finances...', style: TextStyle(fontSize: 13)),
                  ],
                ),
              )
            else if (_spokenResponse != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF131B2E) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome_rounded, size: 16, color: Color(0xFF8B5CF6)),
                        const SizedBox(width: 6),
                        Text(
                          'Assistant Response',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _spokenResponse!,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF080C14),
                      ),
                    ),
                    if (_displayDetails != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _displayDetails!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            // Quick Example Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _buildPromptPill(_voiceService.currentLocale == 'ta_IN' ? "150 டீ செலவு" : "Spent 150 cash on coffee", isDark),
                  _buildPromptPill(_voiceService.currentLocale == 'ta_IN' ? "மீதி பணம் எவ்வளவு?" : "What's my balance?", isDark),
                  _buildPromptPill(_voiceService.currentLocale == 'ta_IN' ? "அனலிடிக்ஸ் திற" : "Open Analytics", isDark),
                  _buildPromptPill(_voiceService.currentLocale == 'ta_IN' ? "500 பெட்ரோல் செலவு" : "Paid 500 petrol cash", isDark),
                  _buildPromptPill(_voiceService.currentLocale == 'ta_IN' ? "SMS புதுப்பி" : "Sync SMS", isDark),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Text Fallback Input Bar
            Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131B2E) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? Colors.white.withOpacity(0.12) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      decoration: const InputDecoration(
                        hintText: 'Or ask or log here... (e.g. spent 200 tea)',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      onSubmitted: (val) => _processQuery(val),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, color: AppTheme.primaryColor),
                    onPressed: () {
                      if (_textController.text.trim().isNotEmpty) {
                        _processQuery(_textController.text.trim());
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromptPill(String prompt, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        backgroundColor: isDark ? const Color(0xFF131B2E) : const Color(0xFFF1F5F9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark ? Colors.white.withOpacity(0.08) : Colors.transparent,
          ),
        ),
        label: Text(
          prompt,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
          ),
        ),
        onPressed: () {
          _textController.text = prompt;
          _processQuery(prompt);
        },
      ),
    );
  }
}