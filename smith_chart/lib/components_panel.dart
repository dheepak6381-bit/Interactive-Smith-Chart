import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/ui/glass_panel.dart';

class ComponentsPanel extends StatelessWidget {
  final CircuitState state;

  const ComponentsPanel({required this.state, super.key});

  @override
  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      opacity: 0.1,
      child: ListView(
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: Color(0xFFFF9800)),
              const SizedBox(width: 8),
              Text(
                'MATCHING MODES',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.orange[800],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildSmallActionButton(
                  context,
                  'Single Stub',
                  Icons.looks_one,
                  const Color(0xFF00C853),
                  () => state.setMatchingMode(MatchingMode.singleStub),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSmallActionButton(
                  context,
                  'Double Stub',
                  Icons.looks_two,
                  const Color(0xFFFF9800),
                  () => state.setMatchingMode(MatchingMode.doubleStub),
                ),
              ),
            ],
          ),
          if (state.matchingMode != MatchingMode.none)
            _buildActionButton(
              context,
              'Reset / No Matching',
              Icons.close,
              Colors.grey,
              () => state.setMatchingMode(MatchingMode.none),
            ),
          const Divider(color: Colors.black12),
          _buildCategoryHeader('Impedances'),
          _buildActionButton(
            context,
            'Set Characteristic Impedance (Z_0)',
            Icons.settings_input_component,
            const Color(0xFF00C853),
            () => _promptValue(
              context,
              'Characteristic Impedance (Ω)',
              (zo) {
                state.updateZo(zo);
              },
            ),
          ),
          _buildActionButton(
            context,
            'Set Load Impedance (Z_L)',
            Icons.input,
            const Color(0xFF00C853), // Green for start
            () => _promptTwovalues(
              context,
              'Real part (R)',
              'Imaginary part (X)',
              (r, x) {
                state.updateLoad(r, x);
              },
            ),
          ),
          _buildActionButton(
            context,
            'Set Target Input Impedance (Z_in)',
            Icons.my_location,
            const Color(0xFFFF9800), // Orange
            () => _promptTwovalues(
              context,
              'Target Real part (R)',
              'Target Imaginary part (X)',
              (r, x) {
                state.updateTargetZin(r, x);
              },
            ),
          ),
          const Divider(color: Colors.black12),
          _buildCategoryHeader('Lumped Elements'),
          _buildActionButton(
            context,
            'Series Resistor',
            Icons.horizontal_rule,
            const Color(0xFF0055FF), // Blue
            () => _promptValue(context, 'Resistance (Ω)', (val) {
              state.addElement(
                SeriesResistor(id: DateTime.now().toString(), resistance: val),
              );
            }),
          ),
          _buildActionButton(
            context,
            'Series Inductor',
            Icons.grain,
            const Color(0xFF0055FF), // Blue
            () => _promptValue(context, 'Inductance (nH)', (val) {
              state.addElement(
                SeriesInductor(id: DateTime.now().toString(), inductance: val),
              );
            }),
          ),
          _buildActionButton(
            context,
            'Series Capacitor',
            Icons.horizontal_rule,
            const Color(0xFF0055FF),
            () => _promptValue(context, 'Capacitance (pF)', (val) {
              state.addElement(
                SeriesCapacitor(
                  id: DateTime.now().toString(),
                  capacitance: val,
                ),
              );
            }),
          ),
          _buildActionButton(
            context,
            'Shunt Resistor',
            Icons.arrow_downward,
            const Color(0xFFD50055), // Dark Magenta
            () => _promptValue(context, 'Resistance (Ω)', (val) {
              state.addElement(
                ShuntResistor(id: DateTime.now().toString(), resistance: val),
              );
            }),
          ),
          _buildActionButton(
            context,
            'Shunt Inductor',
            Icons.arrow_downward,
            const Color(0xFFD50055), // Dark Magenta
            () => _promptValue(context, 'Inductance (nH)', (val) {
              state.addElement(
                ShuntInductor(id: DateTime.now().toString(), inductance: val),
              );
            }),
          ),
          _buildActionButton(
            context,
            'Shunt Capacitor',
            Icons.vertical_align_bottom,
            const Color(0xFFD50055),
            () => _promptValue(context, 'Capacitance (pF)', (val) {
              state.addElement(
                ShuntCapacitor(id: DateTime.now().toString(), capacitance: val),
              );
            }),
          ),
          const Divider(color: Colors.black12),
          _buildCategoryHeader('Distributed Elements'),
          _buildActionButton(
            context,
            'Transmission Line',
            Icons.linear_scale,
            const Color(0xFF6200EE), // Purple
            () => _promptValue(
              context,
              'Electrical Length (λ)',
              (len) {
                state.addElement(
                  TransmissionLine(
                    id: DateTime.now().toString(),
                    length: len,
                    isElectricalLength: true,
                  ),
                );
              },
            ),
          ),
          _buildActionButton(
            context,
            'Shunt Short Stub',
            Icons.call_merge,
            const Color(0xFF6200EE),
            () => _promptValue(
              context,
              'Electrical Length (λ)',
              (len) {
                state.addElement(
                  ShortStub(
                    id: DateTime.now().toString(),
                    length: len,
                    isElectricalLength: true,
                  ),
                );
              },
            ),
          ),
          _buildActionButton(
            context,
            'Shunt Open Stub',
            Icons.call_split,
            const Color(0xFF6200EE),
            () => _promptValue(
              context,
              'Electrical Length (λ)',
              (len) {
                state.addElement(
                  OpenStub(
                    id: DateTime.now().toString(),
                    length: len,
                    isElectricalLength: true,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: Colors.grey[700],
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    String label,
    IconData icon,
    Color accentColor,
    VoidCallback onPressed,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).cardColor,
          foregroundColor: accentColor,
          shadowColor: Colors.black26,
          elevation: isDark ? 0 : 2,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: accentColor.withValues(alpha: 0.4)),
        ),
        onPressed: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              colors: [accentColor.withValues(alpha: 0.05), Colors.transparent],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: accentColor),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).textTheme.bodyLarge?.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmallActionButton(
    BuildContext context,
    String label,
    IconData icon,
    Color accentColor,
    VoidCallback onPressed,
  ) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: Theme.of(context).cardColor,
        foregroundColor: accentColor,
        padding: const EdgeInsets.symmetric(vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        side: BorderSide(color: accentColor.withValues(alpha: 0.3)),
        elevation: 0,
      ),
      onPressed: onPressed,
      child: Column(
        children: [
          Icon(icon, size: 20),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  void _promptValue(
    BuildContext context,
    String label,
    Function(double) onValue,
  ) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).dialogTheme.backgroundColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
          ),
        ),
        title: Text(
          'ADD COMPONENT',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            color: Colors.blue[900],
          ),
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: TextStyle(color: Theme.of(context).hintColor),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.black12),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF0055FF)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0055FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final val = double.tryParse(controller.text);
              if (val != null) {
                onValue(val);
                Navigator.pop(ctx);
              }
            },
            child: const Text('CONFIRM'),
          ),
        ],
      ),
    );
  }

  void _promptTwovalues(
    BuildContext context,
    String label1,
    String label2,
    Function(double, double) onValues,
  ) {
    final controller1 = TextEditingController();
    final controller2 = TextEditingController(text: label2.contains('Velocity') ? '1.0' : '0.0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).dialogTheme.backgroundColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
          ),
        ),
        title: Text(
          'ADD COMPONENT',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            color: Colors.blue[900],
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller1,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
              decoration: InputDecoration(
                labelText: label1,
                labelStyle: TextStyle(color: Theme.of(context).hintColor),
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.black12),
                ),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFF0055FF)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller2,
              keyboardType: TextInputType.number,
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
              decoration: InputDecoration(
                labelText: label2,
                labelStyle: TextStyle(color: Theme.of(context).hintColor),
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.black12),
                ),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFF0055FF)),
                ),
              ),
            ),
            if (label2.contains('Velocity'))
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  "Use 0.66 for Coax, 1.0 for Air",
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0055FF),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final val1 = double.tryParse(controller1.text);
              final val2 = double.tryParse(controller2.text);
              if (val1 != null && val2 != null) {
                onValues(val1, val2);
                Navigator.pop(ctx);
              }
            },
            child: const Text('CONFIRM'),
          ),
        ],
      ),
    );
  }
}
