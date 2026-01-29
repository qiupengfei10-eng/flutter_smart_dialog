import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/src/data/base_controller.dart';
import 'package:flutter_smart_dialog/src/kit/view_utils.dart';
import 'package:flutter_smart_dialog/src/widget/animation/fade_animation.dart';
import 'package:flutter_smart_dialog/src/widget/animation/scale_animation.dart';
import 'package:flutter_smart_dialog/src/widget/animation/slide_animation.dart';

import '../config/enum_config.dart';
import '../data/animation_param.dart';
import '../helper/dialog_proxy.dart';
import 'animation/mask_animation.dart';
import 'helper/mask_event.dart';

class SmartDialogWidget extends StatefulWidget {
  const SmartDialogWidget({
    Key? key,
    required this.child,
    required this.controller,
    required this.onMask,
    required this.alignment,
    required this.usePenetrate,
    required this.animationTime,
    required this.useAnimation,
    required this.animationType,
    required this.nonAnimationTypes,
    this.animationBuilder,
    required this.maskColor,
    required this.maskWidget,
    required this.maskTriggerType,
    required this.ignoreArea,
  }) : super(key: key);

  final Widget child;
  final SmartDialogWidgetController controller;
  final VoidCallback onMask;
  final Alignment alignment;
  final bool usePenetrate;
  final Duration animationTime;
  final bool useAnimation;
  final SmartAnimationType animationType;
  final List<SmartNonAnimationType> nonAnimationTypes;

  /// show 动画
  final AnimationBuilder? animationBuilder;

  final Color maskColor;
  final Widget? maskWidget;
  final SmartMaskTriggerType maskTriggerType;
  final Rect? ignoreArea;

  @override
  State<SmartDialogWidget> createState() => _SmartDialogWidgetState();
}

class _SmartDialogWidgetState extends State<SmartDialogWidget>
    with TickerProviderStateMixin {
  AnimationController? _maskController;
  late AnimationController _showController;
  late AnimationController _dismissController;

  AnimationParam? _animationParam;

  /// ✅ 是否启用「默认双动画」
  bool get _useDefaultAnimation {
    return widget.useAnimation &&
        widget.animationType == SmartAnimationType.moloDefault &&
        widget.alignment == Alignment.center;
  }

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    var duration = widget.animationTime;

    if (!widget.useAnimation ||
        widget.nonAnimationTypes
            .contains(SmartNonAnimationType.openDialog_nonAnimation)) {
      duration = Duration.zero;
    }

    _maskController = AnimationController(vsync: this, duration: duration);
    _showController = AnimationController(vsync: this, duration: duration);
    _dismissController = AnimationController(vsync: this, duration: duration);

    _maskController!.forward();
    _showController.forward();

    ViewUtils.addSafeUse(() {
      _animationParam?.onForward?.call();
    });

    widget.controller._bind(this);
  }

  @override
  void didUpdateWidget(covariant SmartDialogWidget oldWidget) {
    if (oldWidget.child != widget.child) {
      _initControllers();
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: widget.ignoreArea?.left ?? 0,
        top: widget.ignoreArea?.top ?? 0,
        right: widget.ignoreArea?.right ?? 0,
        bottom: widget.ignoreArea?.bottom ?? 0,
      ),
      child: Stack(
        children: [
          /// 遮罩
          MaskEvent(
            maskTriggerType: widget.maskTriggerType,
            onMask: widget.onMask,
            child: MaskAnimation(
              controller: _maskController!,
              maskColor: widget.maskColor,
              maskWidget: widget.maskWidget,
              usePenetrate: widget.usePenetrate,
            ),
          ),

          /// 内容
          Container(
            alignment: widget.alignment,
            child: _buildAnimatedBody(),
          ),
        ],
      ),
    );
  }

  /// =================================================
  /// 🎬 内容动画（show + dismiss 解耦）
  /// =================================================
  Widget _buildAnimatedBody() {
    Widget content = widget.child;

    if (_useDefaultAnimation) {
      content = _defaultDismissAnimation(_dismissController, content);
      return _defaultShowAnimation(_showController, content);
    }

    if (widget.animationBuilder != null) {
      return widget.animationBuilder!(
        _showController,
        content,
        _animationParam = AnimationParam(
          alignment: widget.alignment,
          animationTime: widget.animationTime,
        ),
      );
    }

    return _buildOriginalAnimation(content);
  }

  /// =================================================
  /// 原 SmartDialog 默认动画（完全保留）
  /// =================================================
  Widget _buildOriginalAnimation(Widget content) {
    Widget fade = FadeAnimation(controller: _showController, child: content);
    Widget scale = ScaleAnimation(controller: _showController, child: content);
    Widget slide = SlideAnimation(
      controller: _showController,
      alignment: widget.alignment,
      child: content,
    );

    switch (widget.animationType) {
      case SmartAnimationType.fade:
        return fade;
      case SmartAnimationType.scale:
        return scale;
      case SmartAnimationType.centerFade_otherSlide:
        return widget.alignment == Alignment.center ? fade : slide;
      case SmartAnimationType.centerScale_otherSlide:
        return widget.alignment == Alignment.center ? scale : slide;
      case SmartAnimationType.moloDefault:
        return widget.alignment == Alignment.center ? scale : slide;
    }
  }

  /// =================================================
  /// dismiss 逻辑
  /// =================================================
  Future<void> dismiss({CloseType closeType = CloseType.normal}) async {
    if (_maskController == null) return;

    var duration = widget.animationTime;

    for (var dismissType in widget.nonAnimationTypes) {
      if (widget.controller.judgeDismissDialogType(closeType, dismissType)) {
        duration = Duration.zero;
      }
    }

    if (!widget.useAnimation) {
      duration = Duration.zero;
    }

    _maskController!.duration = duration;
    _showController.duration = duration;
    _dismissController.duration = duration;

    if (_useDefaultAnimation) {
      await _dismissController.forward(from: 0);
    } else {
      _showController.reverse();
    }

    _maskController!.reverse();
    _animationParam?.onDismiss?.call();
    await Future.delayed(duration);
  }

  @override
  void dispose() {
    _maskController?.dispose();
    _showController.dispose();
    _dismissController.dispose();
    super.dispose();
  }
}

/// =================================================
/// controller
/// =================================================
class SmartDialogWidgetController extends BaseController {
  _SmartDialogWidgetState? _state;

  void _bind(_SmartDialogWidgetState state) {
    _state = state;
  }

  @override
  Future<void> dismiss({CloseType closeType = CloseType.normal}) async {
    await _state?.dismiss(closeType: closeType);
  }
}

/// =================================================
/// 默认 show 动画
/// =================================================
Widget _defaultShowAnimation(
  AnimationController controller,
  Widget child,
) {
  final scale = TweenSequence<double>([
    TweenSequenceItem(
      tween:
          Tween(begin: 0.6, end: 1.12).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.12, end: 0.95)
          .chain(CurveTween(curve: Curves.easeInOut)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.95, end: 1.05)
          .chain(CurveTween(curve: Curves.easeInOut)),
      weight: 20,
    ),
    TweenSequenceItem(
      tween:
          Tween(begin: 1.05, end: 1.0).chain(CurveTween(curve: Curves.easeOut)),
      weight: 10,
    ),
  ]).animate(controller);

  return ScaleTransition(scale: scale, child: child);
}

/// =================================================
/// 默认 dismiss 动画
/// =================================================
Widget _defaultDismissAnimation(
  AnimationController controller,
  Widget child,
) {
  final scale = TweenSequence<double>([
    TweenSequenceItem(
      tween:
          Tween(begin: 1.0, end: 1.12).chain(CurveTween(curve: Curves.linear)),
      weight: 60,
    ),
    TweenSequenceItem(
      tween:
          Tween(begin: 1.12, end: 0.0).chain(CurveTween(curve: Curves.linear)),
      weight: 40,
    ),
  ]).animate(controller);

  return ScaleTransition(scale: scale, child: child);
}
