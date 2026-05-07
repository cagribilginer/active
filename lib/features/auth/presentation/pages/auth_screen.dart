import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/auth/presentation/widgets/neo_button.dart';
import 'package:active/features/profile/presentation/controllers/profile_controller.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  late final TabController _tabCtrl;
  bool _isLogin = true;
  bool _agreedToTerms = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging) {
        setState(() {
          _isLogin = _tabCtrl.index == 0;
          _agreedToTerms = false;
        });
        _formKey.currentState?.reset();
        _nameCtrl.clear();
        _passwordCtrl.clear();
        _confirmCtrl.clear();
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _submit(ProfileController ctrl, ProfileState state) async {
    if (!_formKey.currentState!.validate()) return;
    if (!_isLogin && !_agreedToTerms) {
      _showSnack('Please agree to the Terms of Service and Privacy Policy.');
      return;
    }
    try {
      if (_isLogin) {
        await ctrl.signIn(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
      } else {
        await ctrl.signUp(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
        await ctrl.signOut();
        if (!mounted) return;
        _showSnack('Account created 🎉 You can now sign in.');
        _tabCtrl.animateTo(0);
        _nameCtrl.clear();
        _passwordCtrl.clear();
        _confirmCtrl.clear();
        setState(() => _agreedToTerms = false);
      }
    } catch (_) {
      // Error surfaced via state.errorMessage listener
    }
  }

  Future<void> _signInWithGoogle(ProfileController ctrl) async {
    try {
      await ctrl.signInWithGoogle();
      // On success the Supabase session fires, AppGate routes automatically.
    } catch (e) {
      debugPrint('Google Auth Error: $e');
      // Error message is surfaced via the profileStateProvider listener.
    }
  }

  Future<void> _signInWithApple(ProfileController ctrl) async {
    try {
      await ctrl.signInWithApple();
      // On success the Supabase session fires, AppGate routes automatically.
    } catch (e) {
      debugPrint('Apple Auth Error: $e');
      // Error message is surfaced via the profileStateProvider listener.
    }
  }

  void _continueAsGuest() => ref.read(isGuestProvider.notifier).state = true;

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: GoogleFonts.inter(fontSize: 13, color: Colors.white),
        ),
        backgroundColor: NeoColors.black,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileStateProvider);
    final ctrl = ref.read(profileControllerProvider);

    ref.listen<ProfileState>(profileStateProvider, (prev, next) {
      if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showSnack(next.errorMessage!);
      }
    });

    return Scaffold(
      backgroundColor: NeoColors.cream,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── 1. Logo ──────────────────────────────────────────────
                const _LogoRow(),
                const SizedBox(height: 24),

                // ── 2. Badge ─────────────────────────────────────────────
                const _AiTravelBadge(),
                const SizedBox(height: 16),

                // ── 3. Dynamic heading ────────────────────────────────────
                _DynamicHeading(isLogin: _isLogin),
                const SizedBox(height: 24),

                // ── 4. Custom tab bar ─────────────────────────────────────
                _CustomTabBar(
                  isLogin: _isLogin,
                  onLoginTap: () => _tabCtrl.animateTo(0),
                  onSignUpTap: () => _tabCtrl.animateTo(1),
                ),
                const SizedBox(height: 24),

                // ── 5. Input fields ───────────────────────────────────────
                if (!_isLogin) ...[
                  _AuthField(
                    controller: _nameCtrl,
                    label: 'FULL NAME',
                    hint: 'e.g. Alex Rivera',
                    keyboardType: TextInputType.name,
                    prefixIcon: Icons.badge_outlined,
                    textInputAction: TextInputAction.next,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Full name is required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                _AuthField(
                  controller: _emailCtrl,
                  label: 'EMAIL ADDRESS',
                  hint: 'you@example.com',
                  obscureText: false,
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.mail_outline_rounded,
                  textInputAction: TextInputAction.next,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty)
                      return 'Email is required';
                    if (!v.contains('@') || !v.contains('.')) {
                      return 'Enter a valid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                _AuthField(
                  controller: _passwordCtrl,
                  label: 'PASSWORD',
                  hint: 'Minimum 8 characters',
                  obscureText: true,
                  prefixIcon: Icons.lock_outline_rounded,
                  textInputAction: _isLogin
                      ? TextInputAction.done
                      : TextInputAction.next,
                  onFieldSubmitted: _isLogin
                      ? (_) => profileState.isAuthenticating
                            ? null
                            : _submit(ctrl, profileState)
                      : null,
                  validator: (v) {
                    if (v == null || v.length < 8) {
                      return 'Password must be at least 8 characters';
                    }
                    return null;
                  },
                ),

                // ── 6. Forgot password (login only) ───────────────────────
                if (_isLogin) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        // TODO: wire Supabase password-reset email
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 0,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Forgot password?',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: NeoColors.black,
                          decoration: TextDecoration.underline,
                          decorationColor: NeoColors.black,
                        ),
                      ),
                    ),
                  ),
                ],

                // ── 7. Confirm password (sign-up only) ────────────────────
                if (!_isLogin) ...[
                  const SizedBox(height: 14),
                  _AuthField(
                    controller: _confirmCtrl,
                    label: 'CONFIRM PASSWORD',
                    hint: 'Re-enter your password',
                    obscureText: true,
                    prefixIcon: Icons.lock_outline_rounded,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => profileState.isAuthenticating
                        ? null
                        : _submit(ctrl, profileState),
                    validator: (v) => v != _passwordCtrl.text
                        ? 'Passwords do not match'
                        : null,
                  ),

                  // ── 8. Terms checkbox ─────────────────────────────────
                  const SizedBox(height: 16),
                  _TermsCheckbox(
                    value: _agreedToTerms,
                    onChanged: (v) =>
                        setState(() => _agreedToTerms = v ?? false),
                  ),
                ],

                const SizedBox(height: 20),

                // ── 9. Primary button ─────────────────────────────────────
                _PrimaryButton(
                  label: _isLogin ? 'Sign In' : 'Create Account',
                  isLoading: profileState.isAuthenticating,
                  onPressed: profileState.isAuthenticating
                      ? null
                      : () => _submit(ctrl, profileState),
                ),

                const SizedBox(height: 20),

                // ── 10. Or continue with ──────────────────────────────────
                const _OrDivider(),
                const SizedBox(height: 16),

                // ── 11. Social buttons ────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: _SocialButton(
                        label: 'Google',
                        icon: Icons.g_mobiledata_rounded,
                        isLoading: profileState.isAuthenticating,
                        onTap: profileState.isAuthenticating
                            ? () {}
                            : () => _signInWithGoogle(ctrl),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SocialButton(
                        label: 'Apple',
                        icon: Icons.apple_rounded,
                        isLoading: profileState.isAuthenticating,
                        onTap: profileState.isAuthenticating
                            ? () {}
                            : () => _signInWithApple(ctrl),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ── 12. Guest / bottom link ───────────────────────────────
                if (_isLogin) ...[
                  Center(
                    child: GestureDetector(
                      onTap: () => _tabCtrl.animateTo(1),
                      child: RichText(
                        text: TextSpan(
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: NeoColors.textSecondary,
                          ),
                          children: [
                            const TextSpan(text: 'New to A.C.T.I.V.E.? '),
                            TextSpan(
                              text: 'Sign Up',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: NeoColors.black,
                                decoration: TextDecoration.underline,
                                decorationColor: NeoColors.black,
                              ),
                            ),
                            TextSpan(
                              text: ' ›',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: NeoColors.black,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── 13. Continue as Guest ────────────────────────────────
                NeoButton(
                  label: 'Continue as Guest',
                  backgroundColor: NeoColors.white,
                  foregroundColor: NeoColors.black,
                  onPressed: _continueAsGuest,
                  icon: const Icon(Icons.person_outline_rounded, size: 18),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    'Some features are limited for guests.',
                    style: NeoTextStyles.bodySm,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Stateless sub-widgets
// ═══════════════════════════════════════════════════════════════════════════

/// Map-pin logo row: pin icon + A.C.T.I.V.E. title column.
class _LogoRow extends StatelessWidget {
  const _LogoRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _MapPin(),
        const SizedBox(width: 12),
        Expanded(child: _AppNameColumn()),
      ],
    );
  }
}

/// Map-pin with lime fill and an upper inner black circle.
class _MapPin extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const double sz = 52;
    const double innerDot = 14;
    const double innerTop = 13;

    return SizedBox(
      width: sz,
      height: sz,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          const Icon(Icons.location_on, size: sz, color: NeoColors.limeYellow),
          const Icon(
            Icons.location_on_outlined,
            size: sz,
            color: NeoColors.black,
          ),
          Positioned(
            top: innerTop,
            child: Container(
              width: innerDot,
              height: innerDot,
              decoration: const BoxDecoration(
                color: NeoColors.black,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppNameColumn extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'A.C.T.I.V.E.',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: NeoColors.black,
            letterSpacing: -0.5,
            height: 1,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Adaptive Context-aware Travel\nIntelligent Virtual Explorer',
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.w400,
            color: NeoColors.textSecondary,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

/// Black pill badge with lime-yellow location icon + "AI TRAVEL COMPANION".
class _AiTravelBadge extends StatelessWidget {
  const _AiTravelBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: NeoColors.black,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.location_on_rounded,
            size: 11,
            color: NeoColors.limeYellow,
          ),
          const SizedBox(width: 5),
          Text(
            'AI TRAVEL COMPANION',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: NeoColors.limeYellow,
              letterSpacing: 1.8,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated heading that fades + slides when switching tabs.
class _DynamicHeading extends StatelessWidget {
  const _DynamicHeading({required this.isLogin});

  final bool isLogin;

  @override
  Widget build(BuildContext context) {
    final title = isLogin
        ? 'Your journey\nstarts here.'
        : 'Begin your\nadventure.';
    final sub = isLogin
        ? 'Sign in to continue exploring the world with your\nintelligent travel companion.'
        : 'Create your account and let A.C.T.I.V.E.\nplan your perfect trip.';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey(isLogin),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: NeoColors.black,
              letterSpacing: -0.8,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            sub,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: NeoColors.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom tab switcher matching the Figma style:
/// - Rounded container with black border
/// - Active tab: black fill, lime dot, white text
/// - Inactive tab: transparent, grey text
class _CustomTabBar extends StatelessWidget {
  const _CustomTabBar({
    required this.isLogin,
    required this.onLoginTap,
    required this.onSignUpTap,
  });

  final bool isLogin;
  final VoidCallback onLoginTap;
  final VoidCallback onSignUpTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabItem(
              label: 'Login',
              active: isLogin,
              onTap: onLoginTap,
              leftRounded: true,
            ),
          ),
          Container(width: 2, color: NeoColors.black),
          Expanded(
            child: _TabItem(
              label: 'Sign Up',
              active: !isLogin,
              onTap: onSignUpTap,
              leftRounded: false,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.label,
    required this.active,
    required this.onTap,
    required this.leftRounded,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool leftRounded;

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(10);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          color: active ? NeoColors.black : Colors.transparent,
          borderRadius: leftRounded
              ? const BorderRadius.only(topLeft: r, bottomLeft: r)
              : const BorderRadius.only(topRight: r, bottomRight: r),
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (active) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: NeoColors.limeYellow,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : NeoColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded input field matching the Figma screenshot style.
/// Soft grey border, white fill — NOT the hard neo-brutalist style.
class _AuthField extends StatefulWidget {
  const _AuthField({
    required this.controller,
    required this.label,
    this.hint,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.prefixIcon,
    this.validator,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool obscureText;
  final TextInputType keyboardType;
  final IconData? prefixIcon;
  final String? Function(String?)? validator;
  final TextInputAction textInputAction;
  final void Function(String)? onFieldSubmitted;

  @override
  State<_AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<_AuthField> {
  late bool _obscure;

  @override
  void initState() {
    super.initState();
    _obscure = widget.obscureText;
  }

  @override
  void didUpdateWidget(_AuthField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.obscureText != widget.obscureText) {
      _obscure = widget.obscureText;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: NeoColors.black,
            letterSpacing: 0.8,
            height: 1,
          ),
        ),
        const SizedBox(height: 7),
        TextFormField(
          controller: widget.controller,
          obscureText: _obscure,
          keyboardType: widget.keyboardType,
          validator: widget.validator,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: NeoColors.black,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: GoogleFonts.inter(
              fontSize: 15,
              color: const Color(0xFFBBBBBB),
            ),
            filled: true,
            fillColor: Colors.white,
            prefixIcon: widget.prefixIcon != null
                ? Icon(widget.prefixIcon, size: 18, color: NeoColors.textHint)
                : null,
            suffixIcon: widget.obscureText
                ? GestureDetector(
                    onTap: () => setState(() => _obscure = !_obscure),
                    child: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                      color: NeoColors.textHint,
                    ),
                  )
                : null,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: NeoColors.black, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: NeoColors.error),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: NeoColors.error, width: 1.5),
            ),
            errorStyle: GoogleFonts.inter(fontSize: 11, color: NeoColors.error),
          ),
        ),
      ],
    );
  }
}

/// Terms-of-service checkbox row for the Sign Up state.
class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            value: value,
            onChanged: onChanged,
            activeColor: NeoColors.black,
            checkColor: NeoColors.limeYellow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            side: const BorderSide(color: NeoColors.black, width: 1.5),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: GoogleFonts.inter(
                fontSize: 12,
                color: NeoColors.textSecondary,
                height: 1.5,
              ),
              children: [
                const TextSpan(text: "I agree to A.C.T.I.V.E.'s "),
                TextSpan(
                  text: 'Terms of Service',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                    decoration: TextDecoration.underline,
                    decorationColor: NeoColors.black,
                  ),
                ),
                const TextSpan(text: ' and '),
                TextSpan(
                  text: 'Privacy Policy',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                    decoration: TextDecoration.underline,
                    decorationColor: NeoColors.black,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Lime-yellow primary button with centered label and trailing black arrow box.
/// Retains the neo-brutalist hard drop-shadow.
class _PrimaryButton extends StatefulWidget {
  const _PrimaryButton({
    required this.label,
    this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null || widget.isLoading;
    const shift = NeoDimensions.shadowOffset - NeoDimensions.pressedOffset;

    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
      onTapUp: disabled
          ? null
          : (_) {
              setState(() => _pressed = false);
              widget.onPressed?.call();
            },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        height: 58,
        transform: (_pressed && !disabled)
            ? (Matrix4.translationValues(shift, shift, 0))
            : Matrix4.identity(),
        decoration: BoxDecoration(
          color: disabled
              ? NeoColors.limeYellow.withAlpha(160)
              : NeoColors.limeYellow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: NeoColors.black,
            width: NeoDimensions.borderWidth,
          ),
          boxShadow: (_pressed || disabled)
              ? [NeoShadows.pressed]
              : [NeoShadows.hard],
        ),
        child: widget.isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: NeoColors.black,
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Invisible spacer mirrors the arrow box so the label
                    // stays optically centred between both sides.
                    const SizedBox(width: 38),
                    Text(
                      widget.label,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: NeoColors.black,
                      ),
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: NeoColors.black,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: NeoColors.limeYellow,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// "or continue with" styled divider.
class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0xFFDDDDDD), thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'or continue with',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: NeoColors.textSecondary,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        const Expanded(child: Divider(color: Color(0xFFDDDDDD), thickness: 1)),
      ],
    );
  }
}

/// Social sign-in button.
class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isLoading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 50,
        decoration: BoxDecoration(
          color: isLoading ? const Color(0xFFF5F5F5) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isLoading ? const Color(0xFFCCCCCC) : const Color(0xFFE0E0E0),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(NeoColors.black),
                ),
              )
            else
              Icon(icon, size: 22, color: NeoColors.black),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isLoading ? NeoColors.textHint : NeoColors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
