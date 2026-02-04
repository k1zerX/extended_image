import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class TestWidget extends StatefulWidget {
  @override
  State<TestWidget> createState() => _TestWidgetState();
}

class _TestWidgetState extends State<TestWidget> {
  late final VideoContentWidgetController
  _controller = VideoContentWidgetController(
    VideoContentModel(
      NetworkResourceModel.parse(
        'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerMeltdowns.mp4',
      ),
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ContentWidget(controller: _controller);
  }
}

extension ResourceModelExtensions on ResourceModel {
  VideoPlayerController get videoPlayerController {
    final options = VideoPlayerOptions(
      mixWithOthers: true,
      allowBackgroundPlayback: true,
    );

    return switch (this) {
      NetworkResourceModel(:final url) => VideoPlayerController.networkUrl(
        url,
        videoPlayerOptions: options,
      ),
      _ => throw '',
    };
  }
}

extension on VideoPlayerController {
  Future<void> init() async {
    await setVolume(0);
    await setLooping(true);
    await initialize();
    await play();
  }
}

class VideoContentWidgetController extends ContentWidgetController {
  VideoContentWidgetController(this.content)
    : videoPlayerController = content.resource.videoPlayerController..init();

  @override
  final VideoContentModel content;
  final VideoPlayerController videoPlayerController;

  @override
  void dispose() {
    videoPlayerController.dispose();

    super.dispose();
  }
}

class VideoContentWidget extends StatefulWidget {
  const VideoContentWidget(this.controller, {required this.builder, super.key});

  final VideoContentWidgetController controller;
  final Widget Function(BuildContext, Widget) builder;

  @override
  State<VideoContentWidget> createState() => _VideoContentWidgetState();
}

class _VideoContentWidgetState extends State<VideoContentWidget> {
  VideoPlayerController? videoPlayerController;

  void listener() {
    if (videoPlayerController?.value.isInitialized ?? false) {
      setState(removeListener);
    }
  }

  void removeListener() {
    videoPlayerController?.removeListener(listener);
  }

  void updateController() {
    removeListener();

    videoPlayerController =
        widget.controller.videoPlayerController..addListener(listener);
  }

  @override
  void initState() {
    super.initState();

    updateController();
  }

  @override
  void didUpdateWidget(VideoContentWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) updateController();
  }

  @override
  void dispose() {
    removeListener();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const factor = 1 / 3;

    final videoPlayerController = this.videoPlayerController;
    if (videoPlayerController == null ||
        !videoPlayerController.value.isInitialized) {
      // TODO(k1zerX): implement shimmer

      return const SizedBox.square(
        dimension: 1000,
        child: FractionallySizedBox(
          widthFactor: factor,
          heightFactor: factor,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final quarterTurns = videoPlayerController.value.rotationCorrection ~/ 90;
    final size = videoPlayerController.value.size;

    return widget.builder(
      context,
      SizedBox.fromSize(
        size: quarterTurns.isOdd ? size.flipped : size,
        child: VideoPlayer(videoPlayerController),
      ),
    );
  }
}

sealed class ContentWidgetController {
  const ContentWidgetController();

  factory ContentWidgetController.fromContent(ContentModel content) =>
      switch (content) {
        VideoContentModel() => VideoContentWidgetController(content),
        _ => throw '',
      };

  ContentModel get content;

  @mustCallSuper
  void dispose() {}
}

class ContentWidget extends StatefulWidget {
  const ContentWidget({
    required this.controller,
    this.fit = BoxFit.contain,
    this.builder = defaultBuilder,
    super.key,
  }) : _shouldDispose = false;

  // TODO(k1zerX): wrap with another widget that handles controller if one hasn't been provided
  // TODO(k1zerX): cache controllers created here
  // TODO(k1zerX): fix creating new controller every build, try Either<ContentModel, ContentWidgetController>
  ContentWidget.fromContent({
    required ContentModel content,
    this.fit = BoxFit.contain,
    this.builder = defaultBuilder,
    super.key,
  }) : controller = ContentWidgetController.fromContent(content),
       _shouldDispose = true;

  static Widget defaultBuilder(BuildContext context, Widget child) => child;

  final ContentWidgetController controller;
  final BoxFit fit;
  final Widget Function(BuildContext context, Widget child) builder;

  final bool _shouldDispose;
  void disposeIfNeeded() {
    if (_shouldDispose) {
      controller.dispose();
    }
  }

  @override
  State<ContentWidget> createState() => _ContentWidgetState();
}

class _ContentWidgetState extends State<ContentWidget> {
  @override
  void didUpdateWidget(ContentWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    oldWidget.disposeIfNeeded();
  }

  @override
  void dispose() {
    super.dispose();

    widget.disposeIfNeeded();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return FittedBox(
      fit: widget.fit,
      child: switch (controller) {
        VideoContentWidgetController() => VideoContentWidget(
          controller,
          builder: widget.builder,
        ),
        _ => throw '',
      },
    );
  }
}

enum ContentType { image, picture, video }

@immutable
sealed class ContentModel {
  const ContentModel(this.resource);

  factory ContentModel.parse({
    required ContentType type,
    required ResourceModel resource,
  }) => switch (type) {
    ContentType.video => VideoContentModel.new,
    _ => throw '',
  }(resource);

  final ResourceModel resource;

  ContentType get type;

  @override
  List<Object> get props => [type, resource];
}

class VideoContentModel extends ContentModel {
  const VideoContentModel(super.resource);

  @override
  ContentType get type => ContentType.video;
}

enum ResourceType { asset, file, memory, network }

@immutable
sealed class ResourceModel {
  const ResourceModel();

  factory ResourceModel.parse({
    required ResourceType type,
    required String data,
  }) => switch (type) {
    ResourceType.network => NetworkResourceModel.parse,
    _ => throw '',
  }(data);

  ResourceType get type;
  String get data;

  @override
  List<Object> get props => [type, data];
}

class NetworkResourceModel extends ResourceModel {
  const NetworkResourceModel(this.url);

  NetworkResourceModel.parse(String url) : this(Uri.parse(url));

  final Uri url;

  @override
  ResourceType get type => ResourceType.network;

  @override
  String get data => url.toString();
}
