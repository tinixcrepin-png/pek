import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_quill/flutter_quill.dart';
import '../models/block_model.dart' as model;
import '../services/block_service.dart';
import '../services/focus_service.dart';

class BlockEditor extends StatefulWidget {
  final String blockId;
  final String initialContent;
  final FocusNode? focusNode;
  /// Optional external controller from the parent's cache.
  /// If provided, this controller is used directly; no new controller is created.
  final QuillController? externalController;

  const BlockEditor({
    super.key, 
    required this.blockId, 
    required this.initialContent,
    this.focusNode,
    this.externalController,
  });

  @override
  State<BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<BlockEditor>
    with AutomaticKeepAliveClientMixin {
  late QuillController _controller;
  late final FocusNode _focusNode;
  late final ScrollController _scrollController;
  Timer? _debounceTimer;
  bool _ownsController = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _focusNode = widget.focusNode ?? FocusNode();
    _scrollController = ScrollController();
    _initController();
    _focusNode.addListener(_onFocusChanged);
  }

  void _initController() {
    if (widget.externalController != null) {
      // Use the cached controller from the parent — don't recreate it.
      _controller = widget.externalController!;
      _ownsController = false;
      // Listener already attached by the parent cache. No debounce here.
    } else {
      // Fallback: create our own controller (used for root blocks and standalone editors)
      _ownsController = true;
      Document doc;
      try {
        final json = jsonDecode(widget.initialContent);
        doc = Document.fromJson(json);
      } catch (e) {
        doc = Document()..insert(0, widget.initialContent.isEmpty ? '' : widget.initialContent);
      }
      final int cursorPosition = doc.length > 0 ? doc.length - 1 : 0;
      _controller = QuillController(
        document: doc,
        selection: TextSelection.collapsed(offset: cursorPosition),
      );
      // Attach own debounce listener
      _controller.document.changes.listen((_) => _onDocumentChanged());
    }
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
       context.read<FocusService>().setActiveController(_controller);
    } else {
       // 1. If we own the controller, save immediately on blur
       if (_ownsController && mounted) {
         _debounceTimer?.cancel();
         final json = jsonEncode(_controller.document.toDelta().toJson());
         context.read<BlockService>().updateBlockContent(widget.blockId, json);
       }
       // 2. External controller: the parent cache listener handles saving.
       //    We just clear the toolbar reference.
       final focusService = context.read<FocusService>();
       if (focusService.activeController == _controller) {
          focusService.setActiveController(null);
       }
    }
  }

  void _onDocumentChanged() {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      final json = jsonEncode(_controller.document.toDelta().toJson());
      context.read<BlockService>().updateBlockContent(widget.blockId, json);
    });
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _debounceTimer?.cancel();
    _scrollController.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
             Padding(
              padding: const EdgeInsets.only(top: 8.0, bottom: 8.0),
              child: QuillEditor(
                controller: _controller,
                focusNode: _focusNode,
                scrollController: _scrollController,
                config: const QuillEditorConfig(
                  autoFocus: false,
                  placeholder: "Commencez à écrire...",
                  expands: false,
                  scrollable: false,
                  padding: EdgeInsets.zero,
                  enableInteractiveSelection: true,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
