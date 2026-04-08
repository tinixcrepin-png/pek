import 'dart:io';
import 'dart:async';
import 'dart:ui';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/block_model.dart';
import '../widgets/green_dot_menu.dart';
import '../widgets/audio_player_widget.dart';
import '../widgets/pro_audio_player.dart';
import '../services/encryption_service.dart';
import '../services/block_service.dart';
import '../services/audio_playback_service.dart';

/// Registre global : blockId -> state actif, pour permettre à GreenDotMenu
/// de déclencher un re-déchiffrement sans passer par un callback.
final Map<String, _SampleItemState> sampleItemRegistry = {};

class SampleItem extends StatefulWidget {
  final Block block;
  final bool isHighlighted;
  final Widget? dragHandle;
  final List<Block> allSamples; // All samples in the parent for gallery mode
  final String? encryptionKey; // Optional encryption key for sealed folders

  const SampleItem({
    super.key,
    required this.block,
    this.isHighlighted = false,
    this.dragHandle,
    this.allSamples = const [],
    this.encryptionKey,
  });

  @override
  State<SampleItem> createState() => _SampleItemState();
}

class _SampleItemState extends State<SampleItem> {
  // Utilise watch via le build() — ce getter est appelé après context.watch<BlockService>()
  // donc la valeur est toujours fraîche lors du rendu.
  bool get _isPruningMode => _blockService.isPruningMode;
  // Cache for decrypted images to avoid re-decrypting on scroll
  final Map<String, Uint8List> _decryptedImageCache = {};
  // Cache for Future objects — prevents re-launching decrypt on every rebuild
  final Map<String, Future<Uint8List?>> _decryptFutures = {};
  late BlockService _blockService;

  @override
  void initState() {
    super.initState();
    _blockService = context.read<BlockService>();
    sampleItemRegistry[widget.block.id] = this;
  }

  @override
  void dispose() {
    sampleItemRegistry.remove(widget.block.id);
    // Libère le cache mémoire des images déchiffrées quand le widget disparaît
    _decryptedImageCache.clear();
    _decryptFutures.clear();
    super.dispose();
  }

  /// Appelé depuis GreenDotMenu pour forcer le re-déchiffrement de tous les médias
  void forceRedecryptAll() {
    _decryptedImageCache.clear();
    _decryptFutures.clear();
    if (mounted) setState(() {});
  }

  List<String> get _filePaths {
    // Try new format first (filePaths as list)
    final paths = widget.block.metadata?['filePaths'];
    if (paths is List) {
      // Ensure all items are strings
      return paths.whereType<String>().toList();
    }
    
    // Fallback to old format (single filePath)
    final singlePath = widget.block.metadata?['filePath'];
    if (singlePath is String && singlePath.isNotEmpty) {
      return [singlePath];
    }
    
    return [];
  }
  
  String? get _mediaType => widget.block.metadata?['mediaType'] as String?;

  /// Point d'entrée unique pour la galerie — calcule l'index plat sur TOUS les médias du bloc
  void _openGalleryAt(BuildContext context, String targetPath) {
    if (_filePaths.isEmpty) return;

    // Construire la liste aplatie de tous les médias de tous les samples
    // pour trouver l'index global du média cible
    int flatIndex = 0;
    bool found = false;

    for (final sample in widget.allSamples) {
      final paths = _getSampleFilePaths(sample);
      for (final path in paths) {
        if (path == targetPath) {
          found = true;
          break;
        }
        flatIndex++;
      }
      if (found) break;
    }

    if (!found) flatIndex = 0;

    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, _, __) => GalleryViewer(
          samples: widget.allSamples,
          initialFlatIndex: flatIndex,
        ),
        transitionsBuilder: (context, animation, _, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  List<String> _getSampleFilePaths(Block block) {
    final paths = block.metadata?['filePaths'];
    if (paths is List) return paths.whereType<String>().toList();
    final single = block.metadata?['filePath'];
    return single is String ? [single] : [];
  }

  Future<void> _confirmRemoveMedia(String filePath) async {
    debugPrint('[SampleItem] 🗑️ Clic détecté sur suppression: $filePath');
    
    // AudioPlaybackService est un singleton — pas besoin de context.read
    final audioService = AudioPlaybackService();
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce média ?', style: TextStyle(color: Colors.white)),
        content: const Text('Ce fichier sera détruit. Cette action est irréversible.', style: TextStyle(color: Colors.white70)),
        backgroundColor: const Color(0xFF1E1E1E),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(color: Colors.white54))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true), 
            child: const Text('Supprimer', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      )
    );
    
    debugPrint('[SampleItem] Confirmation dialog result: $confirm');
    if (confirm == true && mounted) {
      // 1. Libérer l'audio si en cours de lecture
      if (audioService.currentFilePath == filePath) {
        debugPrint('[SampleItem] Arrêt du lecteur audio avant suppression');
        await audioService.stopAndDispose();
      }
      // 2. Libérer le cache image Flutter pour éviter le verrou fichier sur Android
      if (_isImageFile(filePath)) {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
        await Future.delayed(const Duration(milliseconds: 100));
      }
      // 3. Désactiver le mode pruning
      _blockService.disablePruningMode();
      // 4. Supprimer
      debugPrint('[SampleItem] Appel removeMediaFromSample blockId=${widget.block.id}');
      await _blockService.removeMediaFromSample(widget.block.id, filePath);
      debugPrint('[SampleItem] ✅ removeMediaFromSample terminé');
    }
  }

  @override
  Widget build(BuildContext context) {
    // S'enregistrer pour écouter les passages en mode Édition/Élagage
    context.watch<BlockService>();

    if (_filePaths.isEmpty) {
      print('[SampleItem] RENDU VIDE — filePaths vide pour block=${widget.block.id} metadata=${widget.block.metadata}');
      return const SizedBox.shrink();
    }

    // Separate images and audio files
    final imageFiles = _filePaths.where((path) => _isImageFile(path)).toList();
    final audioFiles = _filePaths.where((path) => _isAudioFile(path)).toList();

    print('[SampleItem] Tentative de rendu de ${_filePaths.length} médias — images=${imageFiles.length} audio=${audioFiles.length}');
    for (final path in _filePaths) {
      final exists = File(path).existsSync();
      final type = _isAudioFile(path) ? 'Audio' : (_isImageFile(path) ? 'Image' : 'Inconnu');
      print('[SampleItem] Type de média détecté: $type | existe sur disque: $exists | $path');
    }

    // If only audio, show audio player
    if (audioFiles.isNotEmpty && imageFiles.isEmpty) {
      return _buildAudioPlayerWithMenu(context);
    }

    // If only images, show image gallery
    if (imageFiles.isNotEmpty && audioFiles.isEmpty) {
      return _buildImageGallery(context, imageFiles);
    }

    // If both, show both in a single unified container
    if (imageFiles.isNotEmpty && audioFiles.isNotEmpty) {
      return _buildUnifiedSample(context, imageFiles, audioFiles);
    }

    return const SizedBox.shrink();
  }

  /// Check if file is an image
  bool _isImageFile(String path) {
    // Strip .enc suffix before checking extension
    final cleanPath = path.endsWith('.enc') ? path.substring(0, path.length - 4) : path;
    final ext = cleanPath.substring(cleanPath.lastIndexOf('.')).toLowerCase();
    return ['.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp', '.svg', '.tiff'].contains(ext);
  }

  /// Check if file is audio
  bool _isAudioFile(String path) {
    // Strip .enc suffix before checking extension
    final cleanPath = path.endsWith('.enc') ? path.substring(0, path.length - 4) : path;
    final ext = cleanPath.substring(cleanPath.lastIndexOf('.')).toLowerCase();
    return ['.mp3', '.wav', '.m4a', '.aac', '.flac', '.ogg', '.wma', '.opus'].contains(ext);
  }

  /// Build image gallery
  Widget _buildImageGallery(BuildContext context, List<String> imagePaths) {
    const maxVisible = 3;
    const thumbnailSize = 80.0;
    
    final displayPaths = imagePaths.take(maxVisible).toList();
    final hasMore = imagePaths.length > maxVisible;
    final remainingCount = imagePaths.length - maxVisible;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: widget.isHighlighted 
            ? Colors.amber.withOpacity(0.08) 
            : Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.isHighlighted 
              ? Colors.amber.withOpacity(0.3) 
              : Colors.white.withOpacity(0.08),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Green Dot Menu (Left)
          GreenDotMenu(
            block: widget.block, 
            isRoot: false,
          ),
          
          const SizedBox(width: 8),
          
          // Horizontal Row of Thumbnails
          Expanded(
            child: SizedBox(
              height: thumbnailSize,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayPaths.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final isLast = index == displayPaths.length - 1;
                  final showOverlay = isLast && hasMore;
                  
                  return GestureDetector(
                    onTap: () => _openGalleryAt(context, displayPaths[index]),
                    child: _buildThumbnail(
                      displayPaths[index],
                      showOverlay,
                      remainingCount,
                      thumbnailSize,
                      // Si c'est le dernier visible et qu'il y a plus, le tap ouvre sur le premier caché
                      onOverlayTap: showOverlay ? () => _openGalleryAt(context, imagePaths[maxVisible]) : null,
                    ),
                  );
                },
              ),
            ),
          ),
          
          const SizedBox(width: 8),
          
          // Drag Handle (Right)
          if (widget.dragHandle != null) widget.dragHandle!,
        ],
      ),
    );
  }

  /// Build audio player with menu and drag handle (supports multiple audio files)
  Widget _buildAudioPlayerWithMenu(BuildContext context) {
    final audioPaths = _filePaths.where((p) => _isAudioFile(p)).toList();
    if (audioPaths.isEmpty) return const SizedBox.shrink();

    final firstPath = audioPaths.first;
    final isEncrypted = EncryptionService.isEncrypted(firstPath);
    // Utiliser la MasterKey depuis la RAM (nouvelle archi)
    final masterKey = isEncrypted ? _blockService.getMasterKeyForBlock(widget.block.id) : null;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.purple.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.purple.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: GreenDotMenu(
              block: widget.block, 
              isRoot: false,
            ),
          ),
          
          const SizedBox(width: 8),
          
          // Audio Players List (Expanded)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...audioPaths.take(2).toList().asMap().entries.map((entry) {
                  final int index = entry.key;
                  final String audioPath = entry.value;
                  final bool isLast = index == (audioPaths.length > 2 ? 1 : audioPaths.length - 1);
                  
                  return Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 8.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: AudioPlayerWidget(
                            filePath: audioPath,
                            masterKey: masterKey,
                            isEncrypted: isEncrypted,
                            onTap: () => _openGalleryAt(context, audioPath),
                          ),
                        ),
                        if (_isPruningMode)
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            onPressed: () => _confirmRemoveMedia(audioPath),
                          ),
                      ],
                    ),
                  );
                }),
                
                if (audioPaths.length > 2)
                  GestureDetector(
                    onTap: () => _openGalleryAt(context, audioPaths[2]),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8.0, left: 4.0),
                      child: Text(
                        '+${audioPaths.length - 2} autres pistes',
                        style: TextStyle(
                          color: Colors.purple.withOpacity(0.7),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.underline,
                          decorationColor: Colors.purple.withOpacity(0.5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          
          const SizedBox(width: 8),
          
          // Drag Handle (Right) - aligned top
          if (widget.dragHandle != null) 
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: widget.dragHandle!,
            ),
        ],
      ),
    );
  }

  /// Build unified sample (images + audio in one container)
  Widget _buildUnifiedSample(BuildContext context, List<String> imagePaths, List<String> audioFiles) {
    const maxVisible = 3;
    const thumbnailSize = 80.0;

    final displayPaths = imagePaths.take(maxVisible).toList();
    final hasMore = imagePaths.length > maxVisible;
    final remainingCount = imagePaths.length - maxVisible;

    final firstAudio = audioFiles.isNotEmpty ? audioFiles.first : '';
    final isEncrypted = EncryptionService.isEncrypted(firstAudio);
    // Utiliser la MasterKey depuis la RAM (nouvelle archi)
    final masterKey = isEncrypted ? _blockService.getMasterKeyForBlock(widget.block.id) : null;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: widget.isHighlighted 
            ? Colors.amber.withOpacity(0.08) 
            : Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.isHighlighted 
              ? Colors.amber.withOpacity(0.3) 
              : Colors.white.withOpacity(0.08),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: GreenDotMenu(
              block: widget.block, 
              isRoot: false,
            ),
          ),
          
          const SizedBox(width: 8),
          
          // Content (Expanded) - Images on top, Audio below
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Images row
                SizedBox(
                  height: thumbnailSize,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayPaths.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final isLast = index == displayPaths.length - 1;
                      final showOverlay = isLast && hasMore;
                      
                      return GestureDetector(
                        onTap: () => _openGalleryAt(context, displayPaths[index]),
                        child: _buildThumbnail(
                          displayPaths[index],
                          showOverlay,
                          remainingCount,
                          thumbnailSize,
                          onOverlayTap: showOverlay ? () => _openGalleryAt(context, imagePaths[maxVisible]) : null,
                        ),
                      );
                    },
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // Audio players (Playlist)
                ...audioFiles.take(2).toList().asMap().entries.map((entry) {
                  final int index = entry.key;
                  final String currentAudioPath = entry.value;
                  final bool isLast = index == (audioFiles.length > 2 ? 1 : audioFiles.length - 1);
                  
                  return Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 8.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: AudioPlayerWidget(
                            filePath: currentAudioPath,
                            masterKey: masterKey,
                            isEncrypted: isEncrypted,
                            onTap: () => _openGalleryAt(context, currentAudioPath),
                          ),
                        ),
                        if (_isPruningMode)
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            onPressed: () => _confirmRemoveMedia(currentAudioPath),
                          ),
                      ],
                    ),
                  );
                }),
                
                if (audioFiles.length > 2)
                  GestureDetector(
                    onTap: () => _openGalleryAt(context, audioFiles[2]),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8.0, left: 4.0),
                      child: Text(
                        '+${audioFiles.length - 2} autres pistes',
                        style: TextStyle(
                          color: Colors.purple.withOpacity(0.7),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.underline,
                          decorationColor: Colors.purple.withOpacity(0.5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          
          const SizedBox(width: 8),
          
          // Drag Handle (Right) - ONE for the whole sample
          if (widget.dragHandle != null) 
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: widget.dragHandle!,
            ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(
    String filePath,
    bool showOverlay,
    int remainingCount,
    double size, {
    VoidCallback? onOverlayTap,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildImageWidget(filePath),
            
            // Overlay "+X" cliquable
            if (showOverlay)
              GestureDetector(
                onTap: onOverlayTap,
                child: Container(
                  color: Colors.black.withOpacity(0.6),
                  child: Center(
                    child: Text(
                      '+$remainingCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              
            // Overlay Élagage (Corbeille)
            if (_isPruningMode)
              Positioned(
                top: 4, right: 4,
                child: GestureDetector(
                  onTap: () => _confirmRemoveMedia(filePath),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close, color: Colors.white, size: 14),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Build image widget - handles both encrypted and unencrypted files
  Widget _buildImageWidget(String filePath) {
    final isEncrypted = EncryptionService.isEncrypted(filePath);
    
    if (isEncrypted) {
      // For encrypted files, we need to get the encryption key from the parent folder
      return _buildEncryptedImageWidget(filePath);
    } else {
      // Regular unencrypted image
      return Image.file(
        File(filePath),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Container(
            color: Colors.grey.withOpacity(0.2),
            child: const Center(
              child: Icon(
                LucideIcons.imageOff,
                color: Colors.grey,
                size: 20,
              ),
            ),
          );
        },
      );
    }
  }

  /// Build encrypted image widget - decrypts in memory with 5s timeout
  Widget _buildEncryptedImageWidget(String encryptedPath) {
    _decryptFutures[encryptedPath] ??= _decryptImageInMemory(encryptedPath);

    return FutureBuilder<Uint8List?>(
      future: _decryptFutures[encryptedPath],
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          print('ERREUR DE DECRYPTAGE: ${snapshot.error} | path=$encryptedPath');
          return _buildImageError(encryptedPath: encryptedPath);
        }

        if (snapshot.connectionState == ConnectionState.done) {
          if (snapshot.data == null) return _buildImageError(encryptedPath: encryptedPath);
          return Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
            errorBuilder: (_, error, __) {
              print('ERROR: Image.memory error: $error');
              return _buildImageError(encryptedPath: encryptedPath);
            },
          );
        }

        // Loading state
        return Container(
          color: Colors.grey.withOpacity(0.2),
          child: const Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
        );
      },
    );
  }

  Widget _buildImageError({String? encryptedPath}) {
    return GestureDetector(
      onTap: encryptedPath != null ? () => forceRedecrypt(encryptedPath) : null,
      child: Container(
        color: Colors.grey.withOpacity(0.15),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image, color: Colors.grey, size: 22),
              if (encryptedPath != null) ...[
                const SizedBox(height: 4),
                const Icon(Icons.refresh, color: Colors.grey, size: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Decrypt image in memory - throws on error so FutureBuilder captures it in snapshot.hasError.
  /// Retry once after 100ms if masterKey not yet loaded. Timeout 5s.
  Future<Uint8List?> _decryptImageInMemory(String encryptedPath) async {
    if (_decryptedImageCache.containsKey(encryptedPath)) {
      return _decryptedImageCache[encryptedPath];
    }

    final file = File(encryptedPath);
    if (!await file.exists()) {
      print('ERROR: [SampleItem] Fichier introuvable: $encryptedPath');
      throw Exception('Fichier introuvable: $encryptedPath');
    }

    // Retry une fois si la MasterKey n'est pas encore chargée en RAM
    Uint8List? masterKey = _blockService.getMasterKeyForBlock(widget.block.id);
    if (masterKey == null) {
      print('WARN: [SampleItem] MasterKey absente — retry dans 100ms...');
      await Future.delayed(const Duration(milliseconds: 100));
      masterKey = _blockService.getMasterKeyForBlock(widget.block.id);
    }
    if (masterKey == null) {
      print('ERROR: [SampleItem] MasterKey toujours absente après retry pour block=${widget.block.id}');
      throw Exception('Dossier verrouillé — clé AES indisponible');
    }

    final decrypted = await EncryptionService.decryptFileToMemoryWithKey(
      encryptedPath,
      masterKey,
    ).timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        print('ERROR: [SampleItem] Timeout déchiffrement: $encryptedPath');
        throw TimeoutException('Déchiffrement trop long', const Duration(seconds: 5));
      },
    );

    _decryptedImageCache[encryptedPath] = decrypted;
    return decrypted;
  }

  /// Force le re-déchiffrement d'une image (vide le cache pour ce chemin)
  void forceRedecrypt(String encryptedPath) {
    _decryptedImageCache.remove(encryptedPath);
    _decryptFutures.remove(encryptedPath);
    if (mounted) setState(() {});
  }
}

/// Gallery Viewer with swipe navigation for all samples
class GalleryViewer extends StatefulWidget {
  final List<Block> samples;
  final int initialFlatIndex;

  const GalleryViewer({
    super.key,
    required this.samples,
    this.initialFlatIndex = 0,
  });

  @override
  State<GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<GalleryViewer> {
  late PageController _pageController;
  late int _currentIndex;
  late BlockService _blockService;
  late List<_GalleryImage> _allImages;
  final Map<String, Uint8List> _decryptedImageCache = {};

  @override
  void initState() {
    super.initState();
    _blockService = context.read<BlockService>();
    
    // Construire _allImages une seule fois — évite le bug PageController.initialPage invalide
    _allImages = [];
    for (final sample in widget.samples) {
      final paths = _getFilePaths(sample);
      for (final path in paths) {
        final mediaType = _isAudioFile(path) ? 'audio' : 'image';
        _allImages.add(_GalleryImage(
          filePath: path,
          mediaType: mediaType,
          blockId: sample.id,
        ));
      }
    }
    
    _currentIndex = widget.initialFlatIndex.clamp(0, _allImages.isNotEmpty ? _allImages.length - 1 : 0);
    _pageController = PageController(initialPage: _currentIndex);
  }

  List<String> _getFilePaths(Block block) {
    final paths = block.metadata?['filePaths'];
    if (paths is List) {
      return paths.whereType<String>().toList();
    }
    // Backward compatibility
    final singlePath = block.metadata?['filePath'];
    return singlePath is String ? [singlePath] : [];
  }

  /// Check if file is audio
  bool _isAudioFile(String path) {
    final cleanPath = path.endsWith('.enc') ? path.substring(0, path.length - 4) : path;
    final ext = cleanPath.substring(cleanPath.lastIndexOf('.')).toLowerCase();
    return ['.mp3', '.wav', '.m4a', '.aac', '.flac', '.ogg', '.wma', '.opus'].contains(ext);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _confirmAndDeleteCurrentMedia() async {
    final image = _allImages[_currentIndex];
    debugPrint('[GalleryViewer] 🗑️ Clic détecté sur suppression index=$_currentIndex path=${image.filePath}');
    
    // AudioPlaybackService est un singleton — pas besoin de context.read
    final audioPlaybackService = AudioPlaybackService();
    final navigator = Navigator.of(context);
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce média ?', style: TextStyle(color: Colors.white)),
        content: const Text('Il sera définitivement retiré de l\'échantillon.', style: TextStyle(color: Colors.white70)),
        backgroundColor: const Color(0xFF1E1E1E),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(color: Colors.white54))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true), 
            child: const Text('Supprimer', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      )
    );
    
    debugPrint('[GalleryViewer] Confirmation dialog result: $confirm');
    if (confirm == true && mounted) {
      // 1. Libérer l'audio si en cours de lecture
      if (image.mediaType == 'audio') {
        if (audioPlaybackService.currentFilePath == image.filePath) {
          debugPrint('[GalleryViewer] Arrêt du lecteur audio avant suppression');
          await audioPlaybackService.stopAndDispose();
        }
      }

      // 2. Libérer le cache image Flutter pour éviter le verrou fichier sur Android
      if (image.mediaType == 'image') {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      }

      // 3. Fermer la galerie immédiatement (feedback UI)
      navigator.pop();

      // 4. Petit délai pour laisser Flutter libérer les handles avant suppression physique
      await Future.delayed(const Duration(milliseconds: 150));

      // 5. Suppression effective
      debugPrint('[GalleryViewer] Appel removeMediaFromSample blockId=${image.blockId}');
      await _blockService.removeMediaFromSample(image.blockId, image.filePath);
      debugPrint('[GalleryViewer] ✅ removeMediaFromSample terminé');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Utiliser _allImages pré-construit dans initState — PageController.initialPage toujours valide
    final allImages = _allImages;

    if (allImages.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: IconButton(
            icon: const Icon(LucideIcons.x, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      );
    }

    return Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
            children: [
            // Blurred Background — tap dessus pour fermer
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(color: Colors.black.withOpacity(0.7)),
              ),
            ),
            
            // PageView for swiping through all images
            PageView.builder(
              controller: _pageController,
              itemCount: allImages.length,
              onPageChanged: (index) {
                setState(() {
                  _currentIndex = index;
                });
                HapticFeedback.lightImpact();
              },
              itemBuilder: (context, index) {
                // Safely clamp index just in case items were deleted
                final safeIndex = index < allImages.length ? index : allImages.length - 1;
                final image = allImages[safeIndex];

                // Image viewer
                if (image.mediaType == 'image') {
                  return Center(
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 4.0,
                      child: _buildGalleryImage(image),
                    ),
                  );
                }

                // Audio player inline dans le PageView — pas de Scaffold pour laisser passer le swipe
                if (image.mediaType == 'audio') {
                  return _buildInlineAudioPage(image);
                }

                return const SizedBox.shrink();
              },
            ),
            
            // Top Bar with counter and close button
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              left: 0,
              right: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Counter
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_currentIndex + 1} / ${allImages.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    
                    // Actions (Delete + Close)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 24),
                          onPressed: _confirmAndDeleteCurrentMedia,
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.5),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: const Icon(LucideIcons.x, color: Colors.white, size: 28),
                          onPressed: () => Navigator.of(context).pop(),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            
            // Navigation hints (left/right arrows)
            if (allImages.length > 1) ...[
              // Left arrow
              if (_currentIndex > 0)
                Positioned(
                  left: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () {
                        _pageController.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.4),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.chevronLeft,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              
              // Right arrow
              if (_currentIndex < allImages.length - 1)
                Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.4),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.chevronRight,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
    );
  }

  /// Build gallery image - handles both encrypted and unencrypted files
  Widget _buildGalleryImage(_GalleryImage image) {
    final isEncrypted = EncryptionService.isEncrypted(image.filePath);
    
    if (isEncrypted) {
      return _buildEncryptedGalleryImage(image);
    } else {
      return Image.file(
        File(image.filePath),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return const Center(
            child: Icon(LucideIcons.imageOff, color: Colors.white54, size: 48),
          );
        },
      );
    }
  }

  /// Build audio page inline dans le PageView — sans Scaffold pour ne pas bloquer le swipe
  Widget _buildInlineAudioPage(_GalleryImage image) {
    final isEncrypted = EncryptionService.isEncrypted(image.filePath);
    final masterKey = isEncrypted ? _getMasterKeyForImage(image) : null;

    return _AudioPageContent(
      filePath: image.filePath,
      masterKey: masterKey,
      isEncrypted: isEncrypted,
    );
  }

  /// Build gallery audio player - handles both encrypted and unencrypted audio
  Widget _buildGalleryAudioPlayer(_GalleryImage image) {
    final isEncrypted = EncryptionService.isEncrypted(image.filePath);

    if (isEncrypted) {
      // Récupérer la MasterKey directement depuis la RAM — synchrone, pas de FutureBuilder
      final masterKey = _getMasterKeyForImage(image);
      if (masterKey == null) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock_outline, color: Colors.white54, size: 48),
              const SizedBox(height: 16),
              Text(
                'Dossier verrouillé',
                style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 16),
              ),
            ],
          ),
        );
      }
      return ProAudioPlayer(
        filePath: image.filePath,
        masterKey: masterKey,
        isEncrypted: true,
        onClose: () => Navigator.pop(context),
      );
    } else {
      return ProAudioPlayer(
        filePath: image.filePath,
        isEncrypted: false,
        onClose: () => Navigator.pop(context),
      );
    }
  }

  /// Build encrypted gallery image - decrypts in memory
  Widget _buildEncryptedGalleryImage(_GalleryImage image) {
    return FutureBuilder<Uint8List?>(
      future: _decryptGalleryImageInMemory(image),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Icon(LucideIcons.imageOff, color: Colors.white54, size: 48),
          );
        }

        if (!snapshot.hasData || snapshot.data == null) {
          return const Center(
            child: SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white54),
              ),
            ),
          );
        }

        // Display decrypted image from memory
        return Image.memory(
          snapshot.data!,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Center(
              child: Icon(LucideIcons.imageOff, color: Colors.white54, size: 48),
            );
          },
        );
      },
    );
  }

  /// Decrypt gallery image in memory
  Future<Uint8List?> _decryptGalleryImageInMemory(_GalleryImage image) async {
    try {
      if (_decryptedImageCache.containsKey(image.filePath)) {
        return _decryptedImageCache[image.filePath];
      }

      final masterKey = _getMasterKeyForImage(image);
      if (masterKey == null) {
        print('ERROR: No MasterKey for gallery image ${image.filePath} (dossier verrouillé ?)');
        return null;
      }

      print('DEBUG: Decrypting gallery image: ${image.filePath}');
      final decrypted = await EncryptionService.decryptFileToMemoryWithKey(
        image.filePath,
        masterKey,
      );

      _decryptedImageCache[image.filePath] = decrypted;
      print('DEBUG: Decrypted and cached gallery image: ${image.filePath}');
      return decrypted;
    } catch (e) {
      print('ERROR: Failed to decrypt gallery image: $e');
      return null;
    }
  }

  /// Retourne la MasterKey pour un média de la galerie via BlockService
  Uint8List? _getMasterKeyForImage(_GalleryImage image) {
    return _blockService.getMasterKeyForBlock(image.blockId);
  }

  /// Kept for backward compat — délègue à _getMasterKeyForImage
  Future<Uint8List?> _getEncryptionKeyForImage(_GalleryImage image) async {
    return _getMasterKeyForImage(image);
  }
}

// Widget audio inline dans le PageView — sans Scaffold, laisse passer les swipes horizontaux
class _AudioPageContent extends StatefulWidget {
  final String filePath;
  final Uint8List? masterKey;
  final bool isEncrypted;

  const _AudioPageContent({
    required this.filePath,
    this.masterKey,
    this.isEncrypted = false,
  });

  @override
  State<_AudioPageContent> createState() => _AudioPageContentState();
}

class _AudioPageContentState extends State<_AudioPageContent> {
  final AudioPlaybackService _audioService = AudioPlaybackService();
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  String? _errorMessage;

  bool get _isActive => _audioService.currentFilePath == widget.filePath;

  @override
  void initState() {
    super.initState();
    _audioService.addListener(_onServiceUpdated);
    // Synchroniser l'état si déjà actif, sinon lancer en background
    if (_isActive) {
      _isPlaying = _audioService.isPlaying;
      _duration = _audioService.duration;
      _position = _audioService.position;
    } else {
      _audioService.playAudio(
        widget.filePath,
        isEncrypted: widget.isEncrypted,
        masterKey: widget.masterKey,
      ).catchError((e) {
        if (mounted) setState(() => _errorMessage = 'Erreur: $e');
      });
    }
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    if (_isActive) {
      setState(() {
        _isPlaying = _audioService.isPlaying;
        _duration = _audioService.duration;
        _position = _audioService.position;
      });
    } else if (_isPlaying) {
      setState(() {
        _isPlaying = false;
        _position = Duration.zero;
      });
    }
  }

  Future<void> _togglePlayPause() async {
    try {
      if (_isPlaying) {
        await _audioService.pauseAudio();
      } else {
        await _audioService.playAudio(
          widget.filePath,
          isEncrypted: widget.isEncrypted,
          masterKey: widget.masterKey,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Erreur de lecture');
    }
  }

  Future<void> _skipBackward() async {
    if (_isActive) {
      final p = _position - const Duration(seconds: 5);
      await _audioService.seek(p.isNegative ? Duration.zero : p);
    }
  }

  Future<void> _skipForward() async {
    if (_isActive) {
      await _audioService.seek(_position + const Duration(seconds: 5));
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _audioService.removeListener(_onServiceUpdated);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLoading = _duration == Duration.zero && !_isPlaying && _errorMessage == null;

    // Pas de Scaffold — juste un Container centré pour laisser le PageView gérer les swipes
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_errorMessage != null) ...[
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 16),
              Text(_errorMessage!, style: const TextStyle(color: Colors.red, fontSize: 16), textAlign: TextAlign.center),
            ] else ...[
              // Album art
              Container(
                width: MediaQuery.of(context).size.width * 0.7,
                height: MediaQuery.of(context).size.width * 0.7,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: Colors.purple.withOpacity(0.15),
                  border: Border.all(color: Colors.purple.withOpacity(0.4), width: 1),
                  boxShadow: [BoxShadow(color: Colors.purple.withOpacity(0.1), blurRadius: 30, offset: const Offset(0, 10))],
                ),
                child: Center(
                  child: isLoading
                      ? const CircularProgressIndicator(color: Colors.purple)
                      : const Icon(LucideIcons.music, color: Colors.purple, size: 72),
                ),
              ),
              const SizedBox(height: 40),

              // Slider
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 6,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                ),
                child: Slider(
                  value: _duration.inMilliseconds > 0
                      ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
                      : 0.0,
                  onChanged: isLoading || !_isActive
                      ? null
                      : (v) => _audioService.seek(Duration(milliseconds: (v * _duration.inMilliseconds).toInt())),
                  activeColor: Colors.purple,
                  inactiveColor: Colors.purple.withOpacity(0.2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_fmt(_position), style: const TextStyle(color: Colors.white, fontSize: 13)),
                    Text(_fmt(_duration), style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Controls
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(LucideIcons.rewind, color: Colors.white, size: 28), onPressed: isLoading ? null : _skipBackward),
                    const Text('-5s', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                  ]),
                  const SizedBox(width: 28),
                  GestureDetector(
                    onTap: isLoading ? null : _togglePlayPause,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isLoading ? Colors.grey : Colors.purple,
                        boxShadow: [BoxShadow(color: Colors.purple.withOpacity(0.5), blurRadius: 16, offset: const Offset(0, 4))],
                      ),
                      child: Icon(_isPlaying ? LucideIcons.pause : LucideIcons.play, color: Colors.white, size: 36),
                    ),
                  ),
                  const SizedBox(width: 28),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(LucideIcons.fastForward, color: Colors.white, size: 28), onPressed: isLoading ? null : _skipForward),
                    const Text('+5s', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                  ]),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Helper class to represent a single image in the gallery
class _GalleryImage {
  final String filePath;
  final String? mediaType;
  final String blockId;

  _GalleryImage({
    required this.filePath,
    required this.mediaType,
    required this.blockId,
  });
}
