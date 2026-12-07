import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

void main() {
  runApp(const SolumReGenApp());
}

class SolumReGenApp extends StatelessWidget {
  const SolumReGenApp({super.key});

  static const Color bgObsidian = Color(0xFF0A0A0C);
  static const Color surfaceCard = Color(0xFF141418);
  static const Color surfaceElevated = Color(0xFF1E1D26);
  static const Color accentPurple = Color(0xFF6E3CBC);
  static const Color accentSoft = Color(0xFF9D72E8);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Project SOLUM-ReGen',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: bgObsidian,
        colorScheme: const ColorScheme.dark(
          primary: accentPurple,
          secondary: accentSoft,
          surface: surfaceCard,
        ),
      ),
      home: const SolumMainShell(),
    );
  }
}

class ChatTurn {
  final bool isUser;
  final String text;
  ChatTurn({required this.isUser, required this.text});
}

class SolumMainShell extends StatefulWidget {
  const SolumMainShell({super.key});

  @override
  State<SolumMainShell> createState() => _SolumMainShellState();
}

class _SolumMainShellState extends State<SolumMainShell> {
  // 0: Home, 1: BLE Sync (UNDEFINE slot), 2: Scanner, 3: History/Compare, 4: Settings
  int _selectedIndex = 0;

  // Simulated BLE soil moisture state from Alfonso, Cavite pineapple plot
  double _soilMoisture = 64.0;
  String _bleStatus = 'BLE Ready (ESP32-ALF-01)';
  String _plotLabel = 'Alfonso Plot A • Queen Pineapple';
  double _surplusKg = 35.0;

  final TextEditingController _promptController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  bool _isSending = false;

  // Replace with your OpenRouter API key during local testing
  static const String _openRouterApiKey = String.fromEnvironment('OPENROUTER_API_KEY');

  final List<ChatTurn> _messages = [
    ChatTurn(
      isUser: false,
      text:
          'Soil moisture is at 64% (Optimal range). Log unsold pineapple kg or ask for byproduct valorization ideas (vinegar, bromelain, dehydrated chunks, or fiber).',
    ),
  ];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _simulateBleSync() async {
    setState(() {
      _bleStatus = 'Scanning BLE GATT characteristics...';
    });
    await Future.delayed(const Duration(milliseconds: 700));
    setState(() {
      _soilMoisture = ((_soilMoisture + 6.5) % 45) + 42; // Keeps realistic 42%-87% range
      _bleStatus = 'Synced via BLE • Ready for 3NF MySQL push';
    });
  }

  Future<void> _pickPineappleScan() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera);
      if (photo == null) return;
      setState(() {
        _messages.add(
          ChatTurn(
            isUser: true,
            text: '[Scanned Pineapple Image: ${photo.name}] Suggest post-harvest valorization for surplus fruit.',
          ),
        );
      });
      await _sendAiPrompt(
        'Evaluate a scanned pineapple batch (${_surplusKg.toStringAsFixed(1)} kg surplus) at $_soilMoisture% field moisture in Alfonso, Cavite. Give concise byproduct conversion options.',
        appendUserMessage: false,
      );
    } catch (_) {
      setState(() {
        _messages.add(
          ChatTurn(
            isUser: false,
            text:
                'Camera unavailable in simulator—logged mock scan for ${_surplusKg.toStringAsFixed(1)} kg surplus pineapple. Recommended: Pineapple vinegar + dehydrated rings.',
          ),
        );
      });
    }
  }

  Future<void> _sendAiPrompt(String rawPrompt, {bool appendUserMessage = true}) async {
    final trimmed = rawPrompt.trim();
    if (trimmed.isEmpty || _isSending) return;

    if (appendUserMessage) {
      setState(() {
        _messages.add(ChatTurn(isUser: true, text: trimmed));
      });
      _promptController.clear();
    }

    setState(() => _isSending = true);

    if (_openRouterApiKey.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 500));
      setState(() {
        _messages.add(
          ChatTurn(
            isUser: false,
            text:
                'For ${_surplusKg.toStringAsFixed(0)} kg surplus pineapple (Soil Moisture: ${_soilMoisture.toStringAsFixed(0)}%): convert crown/peel trimmings into fermented pineapple vinegar or animal feed supplement, and process ripe flesh into dried snacks or jam.',
          ),
        );
        _isSending = false;
      });
      return;
    }

    try {
      final response = await http.post(
        Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer $_openRouterApiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'inclusionai/ling-3.0-flash:free',
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are the SOLUM-ReGen agricultural & post-harvest valorization assistant for pineapple cultivation in Alfonso, Cavite. Keep responses practical, concise, and actionable.',
            },
            {
              'role': 'user',
              'content':
                  'Current BLE soil moisture: ${_soilMoisture.toStringAsFixed(1)}%. Unsold harvest: ${_surplusKg.toStringAsFixed(1)} kg. Query: $trimmed',
            },
          ],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final reply = data['choices'][0]['message']['content'] as String? ?? 'No response returned.';
        setState(() {
          _messages.add(ChatTurn(isUser: false, text: reply.trim()));
        });
      } else {
        setState(() {
          _messages.add(
            ChatTurn(isUser: false, text: 'OpenRouter error (${response.statusCode}). Check API key or network.'),
          );
        });
      }
    } catch (e) {
      setState(() {
        _messages.add(ChatTurn(isUser: false, text: 'Request failed: $e'));
      });
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Widget _buildAnalyticsCard() {
    final normalized = (_soilMoisture / 100).clamp(0.0, 1.0);
    final statusText = _soilMoisture < 40
        ? 'Low Moisture'
        : (_soilMoisture > 80 ? 'High Moisture' : 'Optimal Zone');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SolumReGenApp.surfaceCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SolumReGenApp.accentPurple.withValues(alpha: 0.45)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'ANALYTICS',
                style: TextStyle(letterSpacing: 1.4, fontWeight: FontWeight.w700, fontSize: 12),
              ),
              Text(
                _bleStatus,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 116,
            height: 116,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 116,
                  height: 116,
                  child: CircularProgressIndicator(
                    value: normalized,
                    strokeWidth: 10,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation<Color>(SolumReGenApp.accentSoft),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${_soilMoisture.toStringAsFixed(0)}%',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'MOISTURE',
                      style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _MiniMetricTile(label: 'Plot', value: _plotLabel)),
              const SizedBox(width: 10),
              Expanded(child: _MiniMetricTile(label: 'Status', value: statusText)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAiPanel() {
    return Expanded(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: SolumReGenApp.surfaceCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'AI AND USER INTERACTION',
              style: TextStyle(letterSpacing: 1.1, fontWeight: FontWeight.w600, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return Align(
                    alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      constraints: const BoxConstraints(maxWidth: 320),
                      decoration: BoxDecoration(
                        color: msg.isUser
                            ? SolumReGenApp.accentPurple.withValues(alpha: 0.75)
                            : SolumReGenApp.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(msg.text, style: const TextStyle(fontSize: 13, height: 1.35)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptController,
                    onSubmitted: _sendAiPrompt,
                    decoration: InputDecoration(
                      hintText: 'Ask valorization or moisture advice...',
                      isDense: true,
                      filled: true,
                      fillColor: SolumReGenApp.bgObsidian,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Colors.white12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isSending ? null : () => _sendAiPrompt(_promptController.text),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: SolumReGenApp.accentPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.arrow_forward),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecondaryTabView() {
    switch (_selectedIndex) {
      case 1:
        return _InfoCard(
          title: 'BLE SENSOR SYNC (ESP32)',
          subtitle: 'Connects to field ESP32 nodes over Bluetooth Low Energy and queues payloads for your 3NF MySQL backend.',
          actionLabel: 'Sync ESP32 Telemetry Now',
          onAction: () async {
            await _simulateBleSync();
            setState(() => _selectedIndex = 0);
          },
        );
      case 2:
        return _InfoCard(
          title: 'PINEAPPLE / HARVEST SCANNER',
          subtitle: 'Capture surplus or off-grade pineapple batches to trigger post-harvest valorization recommendations.',
          actionLabel: 'Open Camera Scanner',
          onAction: () async {
            setState(() => _selectedIndex = 0);
            await _pickPineappleScan();
          },
        );
      case 3:
        return _InfoCard(
          title: 'HISTORY & VALORIZATION COMPARE',
          subtitle:
              'Logged Surplus: ${_surplusKg.toStringAsFixed(1)} kg • Latest Moisture: ${_soilMoisture.toStringAsFixed(0)}%. Compare fresh-sale vs. byproduct conversion outputs.',
          actionLabel: 'Back to Home',
          onAction: () => setState(() => _selectedIndex = 0),
        );
      case 4:
      default:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: SolumReGenApp.surfaceCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('FIELD & HARVEST SETTINGS', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text('Unsold Pineapple Surplus: ${_surplusKg.toStringAsFixed(0)} kg'),
              Slider(
                value: _surplusKg,
                min: 5,
                max: 200,
                divisions: 39,
                activeColor: SolumReGenApp.accentSoft,
                onChanged: (val) => setState(() => _surplusKg = val),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _plotLabel,
                decoration: const InputDecoration(labelText: 'Active Plot'),
                items: const [
                  DropdownMenuItem(value: 'Alfonso Plot A • Queen Pineapple', child: Text('Alfonso Plot A • Queen Pineapple')),
                  DropdownMenuItem(value: 'Alfonso Plot B • Smooth Cayenne', child: Text('Alfonso Plot B • Smooth Cayenne')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _plotLabel = v);
                },
              ),
            ],
          ),
        );
    }
  }

  Widget _buildFloatingDock() {
    final items = <({IconData icon, String label})>[
      (icon: Icons.home_rounded, label: 'Home'),
      (icon: Icons.bluetooth_searching_rounded, label: 'BLE Sync'),
      (icon: Icons.qr_code_scanner_rounded, label: 'Scanner'),
      (icon: Icons.history_rounded, label: 'History'),
      (icon: Icons.settings_rounded, label: 'Settings'),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: SolumReGenApp.surfaceElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: SolumReGenApp.accentPurple.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(items.length, (i) {
          final active = _selectedIndex == i;
          return IconButton(
            tooltip: items[i].label,
            onPressed: () {
              if (i == 2) {
                _pickPineappleScan();
              } else {
                setState(() => _selectedIndex = i);
              }
            },
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: active ? SolumReGenApp.accentPurple : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Icon(
                items[i].icon,
                size: 22,
                color: active ? Colors.white : Colors.white70,
              ),
            ),
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: _selectedIndex == 0
              ? Column(
                  children: [
                    _buildAnalyticsCard(),
                    const SizedBox(height: 14),
                    _buildAiPanel(),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: Center(child: _buildSecondaryTabView())),
                  ],
                ),
        ),
      ),
      bottomNavigationBar: _buildFloatingDock(),
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  final String label;
  final String value;
  const _MiniMetricTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: SolumReGenApp.bgObsidian,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  const _InfoCard({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: SolumReGenApp.surfaceCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: SolumReGenApp.accentPurple.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1)),
          const SizedBox(height: 10),
          Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: onAction,
            style: ElevatedButton.styleFrom(
              backgroundColor: SolumReGenApp.accentPurple,
              foregroundColor: Colors.white,
            ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}