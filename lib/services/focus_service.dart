
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

class FocusService extends ChangeNotifier {
  String? _focusedBlockId;
  QuillController? _activeController;

  String? get focusedBlockId => _focusedBlockId;
  QuillController? get activeController => _activeController; // Exposed for Global Toolbar

  void setFocus(String? blockId) {
    if (_focusedBlockId != blockId) {
      _focusedBlockId = blockId;
      notifyListeners();
    }
  }

  void setActiveController(QuillController? controller) {
    if (_activeController != controller) {
      _activeController = controller;
      // Only notify when a REAL controller gains focus (not when clearing to null).
      // This prevents toolbar side-effects when switching focus between blocks.
      if (controller != null) {
        notifyListeners();
      }
    }
  }

  void clearFocus() {
    _focusedBlockId = null;
    // _activeController = null; // Maybe keep it to allow formatting just after typing? 
    // Or clear it? 
    // "Formatage... ne doit pas rester actif si on change de contexte".
    // So yes, clear it.
    _activeController = null;
    notifyListeners();
  }
  
  bool isFocused(String id) => _focusedBlockId == id;
}
