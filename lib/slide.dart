import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Drag the knob to the end to carry on; let go early and it springs back.
class SlideAction extends StatefulWidget {
  const SlideAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.doneLabel,
      required this.color,
      required this.onDone,
      this.onCommit});
  final IconData icon;
  final String label;
  final String doneLabel;
  final Color color;

  /// Called the moment the slide counts, before the success animation.
  final VoidCallback? onCommit;

  /// Called after the success animation.
  final VoidCallback? onDone;

  @override
  State<SlideAction> createState() => _SlideActionState();
}

class _SlideActionState extends State<SlideAction>
    with TickerProviderStateMixin {
  static const _height = 64.0, _knob = 56.0, _gap = 4.0;
  static const _spring =
      SpringDescription(mass: 1, stiffness: 420, damping: 26);

  /// How far the knob is: 0 at the start, 1 at the end.
  late final AnimationController pos =
      AnimationController.unbounded(vsync: this);

  /// The light that runs across the words, and the nudging arrows.
  late final AnimationController idle = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));
  late final AnimationController success = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 520));

  bool held = false;
  bool committed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stays still for people who turned animations off
    if (MediaQuery.of(context).disableAnimations) {
      idle.stop();
    } else if (!idle.isAnimating) {
      idle.repeat();
    }
  }

  @override
  void dispose() {
    pos.dispose();
    idle.dispose();
    success.dispose();
    super.dispose();
  }

  void springBack([double velocity = 0]) =>
      pos.animateWith(SpringSimulation(_spring, pos.value, 0, velocity));

  Future<void> finish() async {
    if (committed) return;
    setState(() => committed = true);
    HapticFeedback.mediumImpact();
    widget.onCommit?.call();
    await pos.animateTo(1,
        duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
    if (!mounted) return;
    await success.forward(from: 0);
    if (!mounted) return;
    widget.onDone?.call();
    // Still here (a form opened, or it was cancelled): make it usable again
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    success.value = 0;
    setState(() => committed = false);
    springBack();
  }

  Widget words(double p) {
    // A soft highlight that travels in the direction to slide
    final t = idle.value * 1.8 - 0.4;
    return Opacity(
      opacity: (1 - p * 1.8).clamp(0.0, 1.0),
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (rect) => LinearGradient(colors: const [
          Color(0xB3FFFFFF),
          Colors.white,
          Color(0xB3FFFFFF),
        ], stops: [
          (t - 0.25).clamp(0.0, 1.0),
          t.clamp(0.0, 1.0),
          (t + 0.25).clamp(0.0, 1.0),
        ]).createShader(rect),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(widget.label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: Colors.white)),
          ),
          const SizedBox(width: 4),
          for (var i = 0; i < 3; i++)
            Opacity(
              // The arrows light up one after another
              opacity: (1 - ((idle.value * 3 - i) % 3) / 3).clamp(0.25, 1.0),
              child: const Align(
                widthFactor: 0.5,
                child: Icon(Icons.chevron_right,
                    size: 20, color: Colors.white),
              ),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final end = box.maxWidth - _knob - _gap * 2;
        final off = widget.onDone == null;
        final base = off ? muted : widget.color;

        void release(double velocity) {
          setState(() => held = false);
          final flung = velocity > 700 && pos.value > 0.55;
          if (pos.value >= 0.85 || flung) {
            finish();
          } else {
            springBack(velocity / end);
          }
        }

        return Semantics(
          button: true,
          label: widget.label,
          onTap: off ? null : finish,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragDown: off || committed
                ? null
                : (_) {
                    pos.stop();
                    setState(() => held = true);
                    HapticFeedback.selectionClick();
                  },
            onHorizontalDragUpdate: off || committed
                ? null
                : (d) => pos.value =
                    (pos.value + d.delta.dx / end).clamp(0.0, 1.0),
            onHorizontalDragEnd: off || committed
                ? null
                : (d) => release(d.primaryVelocity ?? 0),
            onHorizontalDragCancel: off || committed
                ? null
                : () {
                    setState(() => held = false);
                    springBack();
                  },
            // A tap only nudges the knob, to show which way to slide
            onTap: off || committed ? null : () => springBack(2.2),
            child: AnimatedBuilder(
              animation: Listenable.merge([pos, idle, success]),
              builder: (context, _) {
                final p = pos.value.clamp(0.0, 1.0);
                final x = pos.value.clamp(-0.02, 1.0) * end;
                final s = Curves.easeOutBack.transform(success.value);
                return Container(
                  height: _height,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Color.lerp(base, Colors.black, 0.18)!,
                      base,
                    ]),
                    borderRadius: BorderRadius.circular(_height / 2),
                    boxShadow: [
                      BoxShadow(
                          color: base.withAlpha(held || committed ? 130 : 80),
                          blurRadius: held || committed ? 20 : 12,
                          offset: const Offset(0, 5)),
                    ],
                  ),
                  child: Stack(children: [
                    // The trail that follows the knob
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: x + _knob + _gap * 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white
                              .withAlpha((25 + 45 * p).round()),
                          borderRadius: BorderRadius.circular(_height / 2),
                        ),
                      ),
                    ),
                    if (!committed)
                      Positioned.fill(
                        child: Padding(
                          padding:
                              const EdgeInsets.only(left: _knob, right: 8),
                          child: Center(child: words(p)),
                        ),
                      )
                    else
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.only(right: _knob),
                          child: Center(
                            child: Opacity(
                              opacity: success.value,
                              child: Transform.translate(
                                offset: Offset(0, 10 * (1 - s)),
                                child: Text(widget.doneLabel,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // A ring that bursts from the knob on success
                    if (committed && success.value > 0)
                      Positioned(
                        left: _gap + x,
                        top: (_height - _knob) / 2,
                        child: Transform.scale(
                          scale: 1 + success.value * 1.2,
                          child: Container(
                            width: _knob,
                            height: _knob,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: Colors.white.withAlpha(
                                      (200 * (1 - success.value)).round()),
                                  width: 3),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: _gap + x,
                      top: (_height - _knob) / 2,
                      child: AnimatedScale(
                        scale: held ? 1.06 : 1,
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOut,
                        child: Container(
                          width: _knob,
                          height: _knob,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                  color: Color(0x40000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 3)),
                            ],
                          ),
                          child: committed && success.value > 0
                              ? Transform.scale(
                                  scale: s,
                                  child: Icon(Icons.check_rounded,
                                      size: 32, color: base),
                                )
                              : Icon(widget.icon, color: base),
                        ),
                      ),
                    ),
                  ]),
                );
              },
            ),
          ),
        );
      });
}

/// Where the order is, from Confirm to Done. The line fills as it moves on.
class StageSteps extends StatelessWidget {
  const StageSteps({super.key, required this.stage});
  final String stage;

  static const _stages = ['CONFIRMED', 'PREPARING', 'READY', 'DONE'];
  static const _names = ['Confirmed', 'Preparing', 'Ready', 'Done'];

  @override
  Widget build(BuildContext context) {
    final at = _stages.indexOf(stage); // -1 while waiting for confirmation
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: -1, end: at.toDouble()),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOutCubic,
      builder: (context, v, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < _stages.length; i++)
              Expanded(
                child: Column(children: [
                  SizedBox(
                    height: 30,
                    child: Row(children: [
                      Expanded(
                          child: i == 0
                              ? const SizedBox()
                              : _line((v - i + 1) * 2 - 1)),
                      _dot(i <= v + 0.01, i == at),
                      Expanded(
                          child: i == _stages.length - 1
                              ? const SizedBox()
                              : _line((v - i) * 2)),
                    ]),
                  ),
                  const SizedBox(height: 4),
                  Text(_names[i],
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              i == at ? FontWeight.bold : FontWeight.normal,
                          color: i <= at ? espresso : muted)),
                ]),
              ),
          ]),
    );
  }

  Widget _line(double filled) => Container(
        height: 3,
        color: tan,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
            widthFactor: filled.clamp(0.0, 1.0),
            heightFactor: 1,
            child: const ColoredBox(color: brown)),
      );

  Widget _dot(bool reached, bool current) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        width: current ? 30 : 22,
        height: current ? 30 : 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: reached ? brown : Colors.white,
          border: Border.all(color: reached ? brown : tan, width: 2),
          boxShadow: current
              ? [BoxShadow(color: brown.withAlpha(70), spreadRadius: 4)]
              : const [],
        ),
        child: reached
            ? Icon(Icons.check_rounded,
                size: current ? 18 : 14, color: Colors.white)
            : null,
      );
}
