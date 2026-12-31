import 'package:flutter/material.dart';

import 'theme.dart';

/// Drag the knob to the end to carry on. Letting go early slides it back.
class SlideAction extends StatefulWidget {
  const SlideAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.color,
      required this.onDone});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onDone;
  @override
  State<SlideAction> createState() => _SlideActionState();
}

class _SlideActionState extends State<SlideAction> {
  static const _knob = 52.0, _gap = 4.0;
  double x = 0;
  bool dragging = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final end = box.maxWidth - _knob - _gap * 2;
        final off = widget.onDone == null;
        void release() {
          final done = x >= end * 0.85;
          setState(() {
            dragging = false;
            x = 0;
          });
          if (done) widget.onDone?.call();
        }

        return Semantics(
          button: true,
          label: widget.label,
          onTap: widget.onDone,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart:
                off ? null : (_) => setState(() => dragging = true),
            onHorizontalDragUpdate: off
                ? null
                : (d) => setState(() => x = (x + d.delta.dx).clamp(0.0, end)),
            onHorizontalDragEnd: off ? null : (_) => release(),
            onHorizontalDragCancel: off
                ? null
                : () => setState(() {
                      dragging = false;
                      x = 0;
                    }),
            child: Container(
              height: _knob + _gap * 2,
              decoration: BoxDecoration(
                  color: off ? muted : widget.color,
                  borderRadius: BorderRadius.circular(32)),
              child: Stack(children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(left: _knob, right: 12),
                    child: Text('${widget.label}  »',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
                AnimatedPositioned(
                  duration: Duration(milliseconds: dragging ? 0 : 200),
                  left: _gap + x,
                  top: _gap,
                  child: Container(
                    width: _knob,
                    height: _knob,
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle),
                    child: Icon(widget.icon, color: widget.color),
                  ),
                ),
              ]),
            ),
          ),
        );
      });
}

/// Where the order is, from Confirm to Done.
class StageSteps extends StatelessWidget {
  const StageSteps({super.key, required this.stage});
  final String stage;

  static const _stages = ['CONFIRMED', 'PREPARING', 'READY', 'DONE'];
  static const _names = ['Confirmed', 'Preparing', 'Ready', 'Done'];

  @override
  Widget build(BuildContext context) {
    final at = _stages.indexOf(stage); // -1 while waiting for confirmation
    return Row(children: [
      for (var i = 0; i < _stages.length; i++)
        Expanded(
          child: Column(children: [
            Icon(i <= at ? Icons.check_circle : Icons.radio_button_unchecked,
                color: i <= at ? brown : tan),
            const SizedBox(height: 2),
            Text(_names[i],
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: i == at ? FontWeight.bold : FontWeight.normal,
                    color: i <= at ? espresso : muted)),
          ]),
        ),
    ]);
  }
}
