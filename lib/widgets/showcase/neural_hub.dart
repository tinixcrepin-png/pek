import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'mental_dashboard.dart';
import 'action_mode.dart';

class NeuralHub extends StatefulWidget {
  const NeuralHub({super.key});

  @override
  State<NeuralHub> createState() => _NeuralHubState();
}

class _NeuralHubState extends State<NeuralHub> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // 1. BLUR BACKGROUND (Global)
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
              child: Container(
                color: Colors.black.withOpacity(0.40), // Glass effect
              ),
            ),
          ),

          // 2. MAIN CONTENT (PageView)
          PageView(
            controller: _pageController,
            physics: const AlwaysScrollableScrollPhysics(), // Fix Swipe Back
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
              HapticFeedback.selectionClick();
            },
            children: const [
              MentalDashboard(), // View A
              ActionMode(),      // View B
            ],
          ),


          // 4. CLOSE BUTTON (Top Right)
          Align(
            alignment: Alignment.topRight,
            child: SafeArea(
               child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: IconButton(
                     icon: const Icon(LucideIcons.x, color: Colors.white54, size: 24),
                     onPressed: () {
                        Navigator.of(context).pop();
                        HapticFeedback.mediumImpact();
                     },
                  ),
               ),
            ),
          ),
        ],
      ),
    );
  }
}
