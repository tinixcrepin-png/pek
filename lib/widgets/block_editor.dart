import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart' as model;
import '../services/block_service.dart';
import '../services/focus_service.dart';

class BlockEditor extends StatefulWidget {
  final String blockId;
  final String initialContent;
  final FocusNode? focusNode; // Optional

  const BlockEditor({
    super.key, 
    required this.blockId, 
    required this.initialContent,
    this.focusNode,
  });

  @override
  State<BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<BlockEditor> {
  late final QuillController _controller;
  late final FocusNode _focusNode;
  late final ScrollController _scrollController;
  bool _isToolbarVisible = false;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _focusNode = widget.focusNode ?? FocusNode();
    _scrollController = ScrollController();
    _initController();
    
    // Listen to focus changes to update Global Toolbar
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
       context.read<FocusService>().setActiveController(_controller);
    } 
    // We don't clear it on blur immediately to keep toolbar usable if we click it
  }

  void _initController() {
    Document doc;
    try {
      final json = jsonDecode(widget.initialContent);
      doc = Document.fromJson(json);
    } catch (e) {
      doc = Document()..insert(0, widget.initialContent);
    }

    _controller = QuillController(
      document: doc,
      selection: const TextSelection.collapsed(offset: 0),
    );

    _controller.document.changes.listen((event) {
      _onDocumentChanged();
    });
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
    _focusNode.removeListener(_onFocusChanged); // Cleanup
    _debounceTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                  scrollable: false, // Important for ListView nesting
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

