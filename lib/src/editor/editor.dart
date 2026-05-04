import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:extended_image/extended_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;
import 'crop_layer.dart';

part 'image_editor_controller.dart';

///
///  create by zmtzawqlp on 2019/8/22
///

typedef _TickerGetter<T> = T Function(Duration elapsed);
typedef _TickerUpdate<T> = bool Function(T previous, T current);
typedef _TickerBuilder<T> = Widget Function(BuildContext context, T value);

class _TickerWidget<T> extends StatefulWidget {
  const _TickerWidget({
    required this.getter,
    required this.builder,
    this.update = defaultUpdate<dynamic>,
    super.key,
  });

  static bool defaultUpdate<T>(T previous, T current) => previous != current;

  final _TickerGetter<T> getter;
  final _TickerUpdate<T> update;
  final _TickerBuilder<T> builder;

  @override
  State<_TickerWidget<T>> createState() => _TickerWidgetState<T>();
}

class _TickerWidgetState<T> extends State<_TickerWidget<T>>
    with SingleTickerProviderStateMixin {
  late final Ticker ticker = createTicker(onTick);
  late T value = widget.getter(Duration.zero);

  void onTick(Duration elapsed) {
    final newValue = widget.getter(elapsed);
    if (widget.update(value, newValue)) {
      setState(() {
        value = newValue;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(ticker.start());
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, value);
}

class _Opacity extends SingleChildRenderObjectWidget {
  const _Opacity({super.key, required this.opacity, super.child})
    : assert(opacity >= 0.0 && opacity <= 1.0);

  final double opacity;

  @override
  _RenderOpacity createRenderObject(BuildContext context) {
    return _RenderOpacity(opacity: opacity);
  }

  @override
  void updateRenderObject(BuildContext context, _RenderOpacity renderObject) {
    renderObject.opacity = opacity;
  }
}

class _RenderOpacity extends RenderProxyBox {
  /// Creates a partially transparent render object.
  ///
  /// The [opacity] argument must be between 0.0 and 1.0, inclusive.
  _RenderOpacity({double opacity = 1.0, RenderBox? child})
    : assert(opacity >= 0.0 && opacity <= 1.0),
      _opacity = opacity,
      _alpha = ui.Color.getAlphaFromOpacity(opacity),
      super(child);

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  bool get isRepaintBoundary => alwaysNeedsCompositing;

  int _alpha;

  /// The fraction to scale the child's alpha value.
  ///
  /// An opacity of 1.0 is fully opaque. An opacity of 0.0 is fully transparent
  /// (i.e., invisible).
  ///
  /// Values 1.0 and 0.0 are painted with a fast path. Other values
  /// require painting the child into an intermediate buffer, which is
  /// expensive.
  double get opacity => _opacity;
  double _opacity;
  set opacity(double value) {
    assert(value >= 0.0 && value <= 1.0);
    if (_opacity == value) {
      return;
    }
    final bool didNeedCompositing = alwaysNeedsCompositing;
    _opacity = value;
    _alpha = ui.Color.getAlphaFromOpacity(_opacity);
    if (didNeedCompositing != alwaysNeedsCompositing) {
      markNeedsCompositingBitsUpdate();
    }
    markNeedsCompositedLayerUpdate();
  }

  @override
  OffsetLayer updateCompositedLayer({
    required covariant OpacityLayer? oldLayer,
  }) {
    final OpacityLayer layer = oldLayer ?? OpacityLayer();
    layer.alpha = _alpha;
    return layer;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      return;
    }
    super.paint(context, offset);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (child != null) {
      visitor(child!);
    }
  }
}

class _CropPreview extends StatelessWidget {
  const _CropPreview({
    required this.size,
    required this.editActionDetails,
    required this.child,
  });

  final Size? size;
  final EditActionDetails? editActionDetails;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    try {
      final size = this.size!;
      final details = editActionDetails!;
      final angle = details.rotateRadians;
      final needFlip = details.needFlip;

      ui.Rect bounds(ui.Rect rect) =>
          details.getImagePath(rect: rect).getBounds();

      final contentScreenRect = bounds(details.screenDestinationRect!);
      final cropScreenRect = details.screenCropRect!.shift(
        -contentScreenRect.topLeft,
      );
      final contentRect = bounds(ui.Offset.zero & size);

      final ratioX = contentRect.width / contentScreenRect.width;
      final ratioY = contentRect.height / contentScreenRect.height;

      final normalizedRatioX =
          (cropScreenRect.width * ratioX).round() / cropScreenRect.width;
      final normalizedRatioY =
          (cropScreenRect.height * ratioY).round() / cropScreenRect.height;

      final cropRect = ui.Rect.fromLTRB(
        cropScreenRect.left * normalizedRatioX,
        cropScreenRect.top * normalizedRatioY,
        cropScreenRect.right * normalizedRatioX,
        cropScreenRect.bottom * normalizedRatioY,
      );

      final scaleX = size.width / cropRect.width;
      final scaleY = size.height / cropRect.height;
      final scale = max(scaleX, scaleY);

      final absCos = cos(angle).abs();
      final absSin = sin(angle).abs();
      final newSize = Size(
        size.width * absCos + size.height * absSin,
        size.height * absCos + size.width * absSin,
      );
      final correction = newSize.center(Offset.zero) - cropRect.topLeft;
      final cropOffset = cropRect.size.center(Offset.zero);

      final matrix =
          Matrix4.identity()
            ..translateByDouble(correction.dx, correction.dy, 0, 1)
            ..rotateY(needFlip ? pi : 0)
            ..rotateZ(angle)
            ..scaleByDouble(scale, scale, 1, 1)
            ..translateByDouble(-cropOffset.dx, -cropOffset.dy, 0, 1);

      return FittedBox(
        child: SizedBox.fromSize(
          size: cropRect.size,
          child: Transform(transform: matrix, child: child),
        ),
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }
}

class ExtendedImageEditor extends StatefulWidget {
  ExtendedImageEditor({required this.extendedImageState, Key? key})
    : assert(
        extendedImageState.imageWidget.fit == BoxFit.contain,
        'Make sure the image is all painted to crop,the fit of image must be BoxFit.contain',
      ),
      super(key: key);
  final ExtendedImageState extendedImageState;
  @override
  ExtendedImageEditorState createState() => ExtendedImageEditorState();
}

class ExtendedImageEditorState extends State<ExtendedImageEditor>
    with SingleTickerProviderStateMixin, ImageEditorControllerMixin {
  EditActionDetails? _editActionDetails;
  EditorConfig? _editorConfig;
  late double _startingScale;
  // late double _startingRotation;
  late Offset _startingOffset;
  double _detailsScale = 1.0;
  final GlobalKey<ExtendedImageCropLayerState> _layerKey =
      GlobalKey<ExtendedImageCropLayerState>();

  late AnimationController _animationController;

  Animation<double>? _rotationYRadiansAnimation;
  Animation<double>? _rotateRadiansAnimation;
  late VoidFunction _debounceSaveCurrentEditActionDetails;
  bool _rotateCropRect = false;
  Rect? _layoutRect;
  @override
  void initState() {
    super.initState();
    _initGestureConfig();
    _animationController = AnimationController(
      vsync: this,
      duration: Duration.zero,
    );
    _animationController.addListener(_onAnimation);
    _debounceSaveCurrentEditActionDetails = () {
      _saveCurrentState();
    }.debounce(const Duration(milliseconds: 400));
  }

  @override
  void didChangeDependencies() {
    _editorConfig?.controller?._state = this;
    super.didChangeDependencies();
  }

  void _onAnimation() {
    if (_rotateCropRect && _rotateRadiansAnimation != null) {
      _layerKey.currentState?.rotateCropRect(
        _rotateRadiansAnimation!.value - _editActionDetails!.rotateRadians,
      );

      _editActionDetails!.rotateRadians = _rotateRadiansAnimation!.value;
    } else {
      _updateRotate(
        _rotationYRadiansAnimation?.value ??
            _editActionDetails!.rotationYRadians,
        _rotateRadiansAnimation?.value ?? _editActionDetails!.rotateRadians,
      );
    }

    if (_animationController.isCompleted) {
      if (_rotateCropRect) {
        _rotateCropRect = false;
        _layerKey.currentState?.rotateCropRectEnd();
      }

      _saveCurrentState();
      _layerKey.currentState?.pointerDown(false);
      _rotationYRadiansAnimation = null;
      _rotateRadiansAnimation = null;
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _initGestureConfig([ExtendedImageEditor? oldWidget]) {
    if (oldWidget != null &&
        widget.extendedImageState.size != oldWidget.extendedImageState.size) {
      // reset
      _editActionDetails = null;
    }

    if (_editActionDetails == null) {
      final int length = _history.length;
      _history.clear();
      if (length != _history.length) {
        _safeUpdate(() {
          _editorConfig?.controller?._notifyListeners();
        });
      }
    }

    // check config
    final EditorConfig? oldConfig = _editorConfig?.copyWith();

    _editorConfig =
        widget.extendedImageState.imageWidget.initEditorConfigHandler?.call(
          widget.extendedImageState,
        ) ??
        EditorConfig();
    _editorConfig?.controller?._state = this;

    _editActionDetails ??=
        EditActionDetails()
          ..delta = Offset.zero
          ..totalScale = 1.0
          ..preTotalScale = 1.0
          ..cropRectPadding = _editorConfig!.cropRectPadding;

    _editActionDetails!.originalAspectRatio =
        widget.extendedImageState.size.isEmpty
            ? null
            : widget.extendedImageState.size.width /
                widget.extendedImageState.size.height;

    if (_editActionDetails!.cropRect == null) {
      _editActionDetails!.cropAspectRatio = _editorConfig!.cropAspectRatio;
    }

    if (oldConfig != null &&
        oldConfig.cropAspectRatio != config.cropAspectRatio) {
      updateCropAspectRatio(config.cropAspectRatio);
    }

    if (_editActionDetails!.totalScale > config.maxScale) {
      _editActionDetails!.totalScale = config.maxScale;
      _editActionDetails!.getFinalDestinationRect();
      _recalculateCropRect();
    }

    if (oldConfig != null &&
        oldConfig.cropRectPadding != config.cropRectPadding) {
      _editActionDetails!.cropRectPadding = config.cropRectPadding;
      _recalculateCropRect();
    }

    // save after afterPaintImage
    // _currentIndex = -1;
    // _saveCurrentEditActionDetails();
  }

  @override
  void didUpdateWidget(ExtendedImageEditor oldWidget) {
    // _editActionDetails = null;
    _initGestureConfig(oldWidget);
    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    assert(_editActionDetails != null && _editorConfig != null);
    final ExtendedImage extendedImage = widget.extendedImageState.imageWidget;
    final Widget image = ExtendedRawImage(
      child: widget.extendedImageState.child,
      width: extendedImage.width,
      height: extendedImage.height,
      color: extendedImage.color,
      colorBlendMode: extendedImage.colorBlendMode,
      fit: extendedImage.fit,
      alignment: extendedImage.alignment,
      repeat: extendedImage.repeat,
      centerSlice: extendedImage.centerSlice,
      beforePaintImage: extendedImage.beforePaintImage,
      //matchTextDirection: extendedImage.matchTextDirection,
      //don't support TextDirection for editor
      matchTextDirection: false,
      invertColors: widget.extendedImageState.invertColors,
      filterQuality: extendedImage.filterQuality,
      editActionDetails: _editActionDetails,
      afterPaintImage: (Canvas canvas, Rect rect, ui.Image image, Paint paint) {
        extendedImage.afterPaintImage?.call(canvas, rect, image, paint);
        if (_history.isEmpty) {
          _currentIndex = -1;
          _saveCurrentState();
        }
      },
    );
    final Widget image2 = ListenableBuilder(
      listenable: _editorConfig!.controller!,
      builder:
          (context, _) => Padding(
            padding: config.cropRectPadding,
            child: _CropPreview(
              size: _editorConfig!.controller!.size,
              editActionDetails: _editorConfig!.controller!.editActionDetails,
              child: widget.extendedImageState.child,
            ),
          ),
    );

    Widget result = GestureDetector(
      onScaleStart: _handleScaleStart,
      onScaleUpdate: _handleScaleUpdate,
      behavior: _editorConfig!.hitTestBehavior,
      child: IgnorePointer(
        ignoring: _animationController.isAnimating,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned.fill(child: _Opacity(opacity: 0.0, child: image)),
            Positioned.fill(child: image2),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  Rect layoutRect =
                      Offset.zero &
                      Size(constraints.maxWidth, constraints.maxHeight);
                  layoutRect = _getNewCropRect(layoutRect, context);
                  // web screen size may be changed
                  if (_layoutRect != null && _layoutRect != layoutRect) {
                    _safeUpdate(() {
                      _recalculateCropRect();
                    });
                  }
                  _layoutRect = layoutRect;
                  return ExtendedImageCropLayer(
                    editActionDetails: _editActionDetails!,
                    editorConfig: _editorConfig!,
                    layoutRect: layoutRect,
                    cropAutoCenterAnimationIsCompleted: () {
                      _saveCurrentState();
                    },
                    key: _layerKey,
                    fit: BoxFit.contain,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    result = Listener(
      child: result,
      onPointerDown: (_) {
        _layerKey.currentState?.pointerDown(true);
      },
      onPointerUp: (_) {
        _editActionDetails?.screenFocalPoint = null;
        _layerKey.currentState?.pointerDown(false);
        _saveCurrentState();
      },
      onPointerSignal: _handlePointerSignal,
      // onPointerCancel: (_) {
      //   pointerDown(false);
      // },
      behavior: _editorConfig!.hitTestBehavior,
    );
    return result;
  }

  ui.Rect _getNewCropRect(
    ui.Rect layoutRect,
    BuildContext context, {
    bool autoScale = true,
    InitCropRectType? initCropRectType,
  }) {
    final EdgeInsets padding = _editorConfig!.cropRectPadding;

    layoutRect = padding.deflateRect(layoutRect);

    if (_editActionDetails!.cropRect == null) {
      final AlignmentGeometry alignment =
          widget.extendedImageState.imageWidget.alignment;
      //matchTextDirection: extendedImage.matchTextDirection,
      //don't support TextDirection for editor
      final TextDirection? textDirection =
          //extendedImage.matchTextDirection ||
          alignment is! Alignment ? Directionality.of(context) : null;
      final Alignment resolvedAlignment = alignment.resolve(textDirection);
      final Rect destinationRect = getDestinationRect(
        rect: layoutRect,
        inputSize: widget.extendedImageState.size,
        flipHorizontally: false,
        fit: widget.extendedImageState.imageWidget.fit,
        centerSlice: widget.extendedImageState.imageWidget.centerSlice,
        alignment: resolvedAlignment,
      );

      Rect cropRect = _initCropRect(destinationRect);
      initCropRectType ??= _editorConfig!.initCropRectType;
      if (initCropRectType == InitCropRectType.layoutRect &&
          _editActionDetails!.cropAspectRatio != null &&
          _editActionDetails!.cropAspectRatio! > 0) {
        final Rect rect = _initCropRect(layoutRect);
        // layout rect is bigger than image rect
        // it should scale the image to conver crop rect
        if (autoScale) {
          _editActionDetails!.totalScale =
              _editActionDetails!.preTotalScale =
                  destinationRect.width.greaterThan(destinationRect.height)
                      ? rect.height / cropRect.height
                      : rect.width / cropRect.width;
        }

        cropRect = rect;
      }
      _editActionDetails!.cropRect = cropRect;
    }
    return layoutRect;
  }

  Rect _initCropRect(Rect rect) {
    if (_editActionDetails!.cropAspectRatio != null) {
      return _calculateCropRectFromAspectRatio(
        rect,
        _editActionDetails!.cropAspectRatio!,
      );
    }
    if (_editorConfig!.initialCropAspectRatio != null) {
      return _calculateCropRectFromAspectRatio(
        rect,
        _editorConfig!.initialCropAspectRatio!,
      );
    }
    return rect;
  }

  Rect _calculateCropRectFromAspectRatio(Rect rect, double aspectRatio) {
    final ui.Rect cropRect = rect;
    // final Rect cropRect = _editActionDetails!.getRectWithScale(
    //   rect,
    //   totalScale,
    // );
    final double height = min(cropRect.height, cropRect.width / aspectRatio);
    final double width = height * aspectRatio;

    return Rect.fromCenter(
      center: cropRect.center,
      width: width,
      height: height,
    );
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _layerKey.currentState!.pointerDown(true);
    _startingOffset = details.focalPoint;
    _editActionDetails!.screenFocalPoint = details.focalPoint;
    _startingScale = _editActionDetails!.totalScale;
    // _startingRotation = _editActionDetails!.rotateRadian;
    _detailsScale = 1.0;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    _layerKey.currentState!.pointerDown(true);
    if (_layerKey.currentState!.isAnimating ||
        _layerKey.currentState!.isMoving) {
      return;
    }
    double totalScale = _startingScale * details.scale * _editorConfig!.speed;
    final Offset delta =
        details.focalPoint * _editorConfig!.speed - _startingOffset;
    final double scaleDelta = details.scale / _detailsScale;
    // final bool zoomOut = scaleDelta < 1;
    final bool zoomIn = scaleDelta > 1;

    _detailsScale = details.scale;

    _startingOffset = details.focalPoint;
    _editActionDetails!.screenFocalPoint = details.focalPoint;
    // no more zoom
    if (_editActionDetails!.totalScale.equalTo(_editorConfig!.maxScale) &&
        zoomIn) {
      // correct _startingScale
      // details.scale was not calcuated at the moment
      _startingScale =
          _editActionDetails!.totalScale / details.scale / _editorConfig!.speed;

      return;
    }

    totalScale = min(totalScale, _editorConfig!.maxScale);
    if (mounted) {
      setState(() {
        if (
        // (_editorConfig!.gestureRotate && details.rotation != 0) ||
        scaleDelta != 1.0) {
          // _editActionDetails!.updateRotateRadian(
          //   _startingRotation +
          //       _editActionDetails!.reverseRotateRadian(details.rotation),
          //   totalScale,
          // );
          _editActionDetails!.updateScale(totalScale);
        } else if (delta != Offset.zero) {
          ///if we have shift offset, we should clear delta.
          ///we should += delta in case miss delta
          // _editActionDetails!.delta += delta;
          _editActionDetails!.updateDelta(delta);
        }
      });
      _editorConfig!.editActionDetailsIsChanged?.call(_editActionDetails);
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && event.kind == PointerDeviceKind.mouse) {
      _handleScaleStart(ScaleStartDetails(focalPoint: event.position));
      final double dy = event.scrollDelta.dy;
      final double dx = event.scrollDelta.dx;
      _handleScaleUpdate(
        ScaleUpdateDetails(
          focalPoint: event.position,
          scale:
              1.0 +
              _reverseIf(
                (dy.abs() > dx.abs() ? dy : dx) * _editorConfig!.speed / 1000.0,
              ),
        ),
      );
      _debounceSaveCurrentEditActionDetails();
    }
  }

  double _reverseIf(double scaleDetal) {
    if (_editorConfig?.reverseMousePointerScrollDirection ?? false) {
      return -scaleDetal;
    } else {
      return scaleDetal;
    }
  }

  @override
  Rect? getCropRect() {
    if (_editActionDetails == null) {
      return null;
    }

    Rect? cropScreen = _editActionDetails!.screenCropRect;
    Rect? imageScreenRect = _editActionDetails!.screenDestinationRect;

    if (cropScreen == null || imageScreenRect == null) {
      return null;
    }

    final Path path = _editActionDetails!.getImagePath();

    imageScreenRect = path.getBounds();

    // move to zero
    cropScreen = cropScreen.shift(-imageScreenRect.topLeft);

    imageScreenRect = imageScreenRect.shift(-imageScreenRect.topLeft);

    // rotate Physical rect
    Rect physicalimageRect = Offset.zero & widget.extendedImageState.size;

    final Path physicalimagePath = _editActionDetails!.getImagePath(
      rect: physicalimageRect,
    );
    physicalimageRect = physicalimagePath.getBounds();

    final double ratioX = physicalimageRect.width / imageScreenRect.width;
    final double ratioY = physicalimageRect.height / imageScreenRect.height;

    final Rect cropImageRect = Rect.fromLTWH(
      cropScreen.left * ratioX,
      cropScreen.top * ratioY,
      cropScreen.width * ratioX,
      cropScreen.height * ratioY,
    );
    return cropImageRect;
  }

  EditActionDetails? get editAction => _editActionDetails;

  final List<EditActionDetails> _history = <EditActionDetails>[];

  /// rotateCropRect works only when degree % 90 == 0 && (degree ~/ 90).isOdd
  @override
  void rotate({
    double degree = 90,
    bool animation = false,
    Duration duration = const Duration(milliseconds: 200),
    bool rotateCropRect = true,
  }) {
    if (_animationController.isAnimating) {
      return;
    }
    if (_layerKey.currentState == null) {
      return;
    }
    final double rotateRadians = radians(degree);
    if (rotateRadians.isZero) {
      return;
    }

    final double begin = _editActionDetails!.rotateRadians;
    final double end =
        begin + _editActionDetails!.reverseRotateRadians(rotateRadians);

    if (rotateCropRect && degree % 90 == 0 && (degree ~/ 90).isOdd) {
      _rotateCropRect = true;

      final double? cropAspectRatio = _editActionDetails?.cropAspectRatio;
      if (cropAspectRatio != null) {
        _editActionDetails?.cropAspectRatio = 1 / cropAspectRatio;
      }

      _layerKey.currentState?.rotateCropRectStart();
    }

    if (animation) {
      _animationController.duration = duration;
      _rotateRadiansAnimation = Tween<double>(
        begin: begin,
        end: end,
      ).animate(_animationController);
      _layerKey.currentState?.pointerDown(true);
      _animationController.forward(from: 0);
    } else {
      if (_rotateCropRect) {
        _layerKey.currentState?.rotateCropRect(rotateRadians);
        _editActionDetails!.rotateRadians = end;
        _layerKey.currentState?.rotateCropRectEnd();
        _rotateCropRect = false;
      } else {
        _updateRotate(_editActionDetails!.rotationYRadians, end);
      }

      _debounceSaveCurrentEditActionDetails();
    }
  }

  @override
  void flip({
    bool animation = false,
    Duration duration = const Duration(milliseconds: 200),
  }) {
    if (_animationController.isAnimating) {
      return;
    }

    assert(_editActionDetails != null && _editorConfig != null);

    final double begin = _editActionDetails!.rotationYRadians;

    double end = 0.0;

    if (begin == 0.0) {
      end = pi;
    } else {
      end = 0.0;
    }

    if (animation) {
      _animationController.duration = duration;
      _rotationYRadiansAnimation = Tween<double>(
        begin: begin,
        end: end,
      ).animate(_animationController);
      _layerKey.currentState?.pointerDown(true);
      _animationController.forward(from: 0);
    } else {
      _updateRotate(end, _editActionDetails!.rotateRadians);
      _saveCurrentState();
    }
  }

  void _updateRotate(double rotationYRadians, double rotateRadians) {
    setState(() {
      _editActionDetails!.rotationYRadians = rotationYRadians;
      _editActionDetails!.updateRotateRadians(
        rotateRadians,
        _editorConfig!.maxScale,
      );

      _editorConfig!.editActionDetailsIsChanged?.call(_editActionDetails);
    });
  }

  @override
  void reset() {
    if (_animationController.isAnimating) {
      _animationController.stop();
    }
    setState(() {
      _editorConfig = null;
      _editActionDetails = null;
      if (_rotateCropRect) {
        _rotateCropRect = false;
        _layerKey.currentState?.rotateCropRectEnd();
      }

      _layerKey.currentState?.pointerDown(false);
      _rotationYRadiansAnimation = null;
      _rotateRadiansAnimation = null;
      _initGestureConfig();
      _editorConfig!.editActionDetailsIsChanged?.call(_editActionDetails);
    });
  }

  @override
  void redo() {
    if (_animationController.isAnimating) {
      return;
    }
    if (canRedo) {
      setState(() {
        _currentIndex = _currentIndex + 1;
        _editActionDetails = _history[_currentIndex].copyWith();
        if (_editActionDetails!.config != null) {
          _editorConfig = _editActionDetails!.config;
        }
        _editorConfig!.controller?._notifyListeners();
        _editorConfig!.editActionDetailsIsChanged?.call(_editActionDetails);
      });
    }
  }

  @override
  void undo() {
    if (_animationController.isAnimating) {
      return;
    }
    if (canUndo) {
      setState(() {
        _currentIndex = _currentIndex - 1;
        _editActionDetails = _history[_currentIndex].copyWith();
        if (_editActionDetails!.config != null) {
          _editorConfig = _editActionDetails!.config;
        }
        _editorConfig!.controller?._notifyListeners();
        _editorConfig!.editActionDetailsIsChanged?.call(_editActionDetails);
      });
    }
  }

  @override
  bool get canRedo {
    if (_editActionDetails == null) {
      return false;
    }

    return _currentIndex < _history.length - 1;
  }

  @override
  bool get canUndo {
    if (_editActionDetails == null) {
      return false;
    }

    return _currentIndex > 0;
  }

  int _currentIndex = -1;
  void _saveCurrentState() {
    final Offset? screenCropRectCenter =
        _editActionDetails?.screenCropRect?.center;
    final Offset? rawDestinationRectCenter =
        _editActionDetails?.rawDestinationRect?.center;
    // crop rect auto center isAnimating
    if (!screenCropRectCenter.isSame(rawDestinationRectCenter)) {
      return;
    }

    if (_currentIndex >= 0 &&
        _history.isNotEmpty &&
        _editActionDetails == _history.last) {
      return;
    }

    // new edit action details
    // clear redo history
    //
    if (_currentIndex + 1 < _history.length) {
      _history.removeRange(_currentIndex + 1, _history.length);
    }
    final EditActionDetails ad = _editActionDetails!.copyWith();
    ad.config = _editorConfig;
    _history.add(ad);

    _currentIndex = _history.length - 1;

    _safeUpdate(() {
      _editorConfig!.controller?._notifyListeners();
    });
  }

  void _safeUpdate(VoidCallback fn) {
    final SchedulerPhase schedulerPhase =
        SchedulerBinding.instance.schedulerPhase;
    if (schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          fn();
        }
      });
    } else {
      if (mounted) {
        fn();
      }
    }
  }

  @override
  void updateCropAspectRatio(double? aspectRatio) {
    if (_editActionDetails?.cropAspectRatio == aspectRatio) {
      return;
    }

    _editActionDetails?.cropAspectRatio = aspectRatio;
    // do not need to update ui
    // CropAspectRatios.custom
    if (aspectRatio == null) {
      return;
    }

    final ui.Rect newCropRect = _recalculateCropRect();
    _layerKey.currentState?.updateCropRect(newCropRect);

    _saveCurrentState();
  }

  ui.Rect _recalculateCropRect() {
    if (_editActionDetails == null) {
      return Rect.zero;
    }
    _editActionDetails?.cropRect = null;
    // re-init crop rect
    Rect layoutRect = Offset.zero & _editActionDetails!.layoutRect!.size;
    final ui.Rect sreenImageRect =
        _editActionDetails!.getImagePath().getBounds();

    layoutRect = _getNewCropRect(
      layoutRect,
      context,
      autoScale: false,
      initCropRectType:
          _editActionDetails!.layoutRect!.containsRect(sreenImageRect)
              ? InitCropRectType.imageRect
              : InitCropRectType.layoutRect,
    );

    _editActionDetails!.scaleToFitRect(_editorConfig!.maxScale);
    return _editActionDetails!.cropRect!;
  }

  @override
  int get currentIndex => _currentIndex;

  @override
  List<EditActionDetails> get history => _history;

  @override
  void saveCurrentState() {
    _saveCurrentState();
  }

  @override
  void updateConfig(EditorConfig config) {
    final EditorConfig oldConfig = _editorConfig!.copyWith();
    if (oldConfig == config) {
      return;
    }
    _editorConfig = config;

    setState(() {
      if (oldConfig.cropAspectRatio != config.cropAspectRatio) {
        updateCropAspectRatio(config.cropAspectRatio);
      }

      if (_editActionDetails!.totalScale > config.maxScale) {
        _editActionDetails!.totalScale = config.maxScale;
        _editActionDetails!.getFinalDestinationRect();
        _recalculateCropRect();
      }
      if (oldConfig.cropRectPadding != config.cropRectPadding) {
        _editActionDetails!.cropRectPadding = config.cropRectPadding;
        _recalculateCropRect();
      }
    });

    _saveCurrentState();
  }

  @override
  EditorConfig get config => _editorConfig!;
}
