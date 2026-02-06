import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class AnimatedInputField extends StatefulWidget {
  final String labelText;
  final IconData prefixIcon;
  final IconData? suffixIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final void Function(String?)? onSaved;
  final void Function()? onSuffixPressed;
  final TextEditingController? controller;
  final int? maxLines;

  const AnimatedInputField({
    super.key,
    required this.labelText,
    required this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
    this.onSaved,
    this.onSuffixPressed,
    this.controller,
    this.maxLines = 1,
  });

  @override
  State<AnimatedInputField> createState() => _AnimatedInputFieldState();
}

class _AnimatedInputFieldState extends State<AnimatedInputField>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _labelAnimation;
  late Animation<double> _iconAnimation;
  late Animation<Color?> _borderColorAnimation;
  final FocusNode _focusNode = FocusNode();

  bool _isFocused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    _labelAnimation = Tween<double>(begin: 1.0, end: 0.8).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _iconAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _borderColorAnimation = ColorTween(
      begin: Colors.grey.withOpacity(0.5),
      end: Colors.blue,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _focusNode.addListener(_handleFocusChange);
    if (widget.controller != null) {
      widget.controller!.addListener(_handleTextChange);
    }

    // Initialize with text if controller has value
    if (widget.controller?.text.isNotEmpty == true) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _handleTextChange();
        _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    if (widget.controller != null) {
      widget.controller!.removeListener(_handleTextChange);
    }
    super.dispose();
  }

  void _handleFocusChange() {
    setState(() {
      _isFocused = _focusNode.hasFocus;
      if (_isFocused || _hasText) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  void _handleTextChange() {
    setState(() {
      _hasText = widget.controller?.text.isNotEmpty == true;
      if (_isFocused || _hasText) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _borderColorAnimation.value ?? Colors.grey.withOpacity(0.5),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 8, top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.scale(
                  scale: _labelAnimation.value,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.labelText,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 14,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Transform.scale(
                      scale: _iconAnimation.value,
                      child: Icon(
                        widget.prefixIcon,
                        color: _isFocused ? Colors.blue : Colors.white.withOpacity(0.7),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: widget.controller,
                        focusNode: _focusNode,
                        obscureText: widget.obscureText,
                        keyboardType: widget.keyboardType,
                        validator: widget.validator,
                        onSaved: widget.onSaved,
                        maxLines: widget.maxLines,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.only(bottom: 10),
                        ),
                      ),
                    ),
                    if (widget.suffixIcon != null)
                      IconButton(
                        icon: Icon(
                          widget.suffixIcon,
                          color: Colors.white.withOpacity(0.7),
                          size: 20,
                        ),
                        onPressed: widget.onSuffixPressed,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}