import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/auth_validation.dart';

/// The frame every auth screen shares: the ambient brand background, an
/// optional back button, a big title and a subtitle, then the form. Scrolls
/// when the keyboard is up. RN: `LOGIN_STYLES` / `AUTH_STYLES` + `AnimatedBackground`.
///
/// [backgroundVideoUrl] plays a muted, looping video behind the form (Login and
/// Signup); null keeps the plain ambient background.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.onBack,
    this.backgroundVideoUrl,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final String? backgroundVideoUrl;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.chumme.colors;
    final videoUrl = backgroundVideoUrl;
    return Scaffold(
      body: ChummeAmbientBackground(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (videoUrl != null) ChummeBackgroundVideo(url: videoUrl),
            SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s6,
                  ChummeSpace.s4,
                  ChummeSpace.s6,
                  ChummeSpace.s8,
                ),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: onBack == null
                        ? const SizedBox(height: 44)
                        : ChummeIconButton(
                            icon: const Icon(PhosphorIconsBold.caretLeft),
                            semanticLabel: 'Back',
                            onPressed: onBack,
                          ),
                  ),
                  const SizedBox(height: ChummeSpace.s7),
                  Text(title, style: text.displayMedium),
                  if (subtitle != null) ...[
                    const SizedBox(height: ChummeSpace.s2),
                    Text(subtitle!, style: text.bodyLarge?.copyWith(color: colors.textSecondary)),
                  ],
                  const SizedBox(height: ChummeSpace.s7),
                  ...children,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// RN `components/ui/Input`: leading icon, placeholder, inline error, and an
/// eye toggle for passwords.
class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.password = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool password;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final int? maxLength;
  final TextCapitalization textCapitalization;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        obscureText: widget.password && _hidden,
        enableSuggestions: !widget.password,
        autocorrect: false,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        autofillHints: widget.autofillHints,
        maxLength: widget.maxLength,
        decoration: InputDecoration(
          hintText: widget.hint,
          counterText: '',
          errorText: (error == null || error.isEmpty) ? null : error,
          errorMaxLines: 3,
          prefixIcon: Icon(widget.icon, size: 20),
          suffixIcon: widget.password
              ? IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _hidden ? PhosphorIconsRegular.eye : PhosphorIconsRegular.eyeSlash,
                    size: 20,
                  ),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : null,
        ),
      ),
    );
  }
}

/// RN `components/shared/PasswordChecklist`: three rules that tick green.
class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final rules = passwordRules(password);
    return Padding(
      padding: const EdgeInsets.only(left: ChummeSpace.s1, bottom: ChummeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ChummeSpace.s1,
        children: [
          _CheckItem(label: 'At least 8 characters', ok: rules.minLength),
          _CheckItem(label: 'Contains a number', ok: rules.number),
          _CheckItem(label: 'Upper & lowercase', ok: rules.upperAndLower),
        ],
      ),
    );
  }
}

class _CheckItem extends StatelessWidget {
  const _CheckItem({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final color = ok ? ChummePalette.mint400 : context.chumme.colors.textMuted;
    return Semantics(
      label: '$label: ${ok ? 'met' : 'not met'}',
      excludeSemantics: true,
      child: Row(
        spacing: ChummeSpace.s2,
        children: [
          Icon(
            ok ? PhosphorIconsFill.checkCircle : PhosphorIconsRegular.circle,
            size: 14,
            color: color,
          ),
          Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// RN `OTPInput`: six digit boxes. One hidden field takes the input, so paste,
/// backspace and SMS autofill behave like a normal text field.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.controller, this.onChanged, this.onCompleted});

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onCompleted;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
    _focus.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    _focus.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    final text = Theme.of(context).textTheme;
    final value = widget.controller.text;
    const length = AuthLimits.otpLength;
    return Semantics(
      label: 'Verification code, $length digits',
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(length, (i) {
                final active = _focus.hasFocus && i == value.length.clamp(0, length - 1);
                return Container(
                  width: 46,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.glassSurface,
                    borderRadius: BorderRadius.circular(ChummeRadius.sm),
                    border: Border.all(
                      color: active ? colors.brandPrimary : colors.borderStrong,
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: Text(i < value.length ? value[i] : '', style: text.titleLarge),
                );
              }),
            ),
            // The real input: invisible, on top, so taps and paste land on it.
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: length,
                  showCursor: false,
                  enableInteractiveSelection: false,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(counterText: '', border: InputBorder.none),
                  onChanged: (v) {
                    widget.onChanged?.call(v);
                    if (v.length == length) widget.onCompleted?.call(v);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "New to Chumme? **Create Account**": a sentence with one tappable link.
class AuthLinkRow extends StatelessWidget {
  const AuthLinkRow({super.key, required this.prompt, required this.action, required this.onTap});

  final String prompt;
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.chumme.colors;
    // A Wrap, so large text or a narrow phone puts the link on its own line.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: text.bodyMedium?.copyWith(color: colors.textSecondary)),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s1),
            minimumSize: const Size(0, 44),
          ),
          child: Text(action, style: text.titleSmall?.copyWith(color: colors.brandPrimary)),
        ),
      ],
    );
  }
}

/// A hairline, a caption, a hairline: separates the password form from the
/// social sign-in buttons (RN `SocialLoginSection`).
class AuthDivider extends StatelessWidget {
  const AuthDivider(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    final line = Expanded(child: Divider(height: 1, color: colors.hairlineLight));
    return ExcludeSemantics(
      child: Row(
        spacing: ChummeSpace.s3,
        children: [
          line,
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
          line,
        ],
      ),
    );
  }
}

/// "Continue with Google": the white pill Google's branding asks for, in both
/// themes. Port of RN `components/shared/GoogleSignInButton.tsx`.
///
/// Like [ChummeButton], [loading] blocks presses without dimming; [onPressed]
/// null dims it.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.loading = false,
    this.label = 'Continue with Google',
  });

  final VoidCallback? onPressed;
  final bool loading;
  final String label;

  static const _ink = ChummePalette.googleInk;

  @override
  Widget build(BuildContext context) {
    return ChummePressable(
      onPressed: onPressed,
      enabled: !loading,
      focusShape: const StadiumBorder(),
      semanticLabel: loading ? 'Signing in with Google, please wait' : label,
      semanticValue: loading ? 'Loading' : null,
      child: DecoratedBox(
        decoration: const ShapeDecoration(
          color: ChummePalette.white,
          shape: StadiumBorder(side: BorderSide(color: ChummePalette.shadow8)),
          shadows: [BoxShadow(color: ChummePalette.shadow8, blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: ChummeSpace.s3,
              children: [
                if (loading)
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _ink),
                  )
                else
                  const SizedBox.square(
                    dimension: 20,
                    child: CustomPaint(painter: _GoogleGPainter()),
                  ),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: _ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The four-colour Google "G", drawn as arcs so it needs no asset.
class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  static const _blue = ChummePalette.googleBlue;
  static const _green = ChummePalette.googleGreen;
  static const _yellow = ChummePalette.googleYellow;
  static const _red = ChummePalette.googleRed;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.2;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (s - stroke) / 2,
    );
    Paint ring(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const rad = 3.141592653589793 / 180;

    // Angles run clockwise from 3 o'clock. The open gap on the right is where
    // the bar of the G goes.
    canvas.drawArc(rect, 195 * rad, 90 * rad, false, ring(_red)); // top
    canvas.drawArc(rect, 135 * rad, 60 * rad, false, ring(_yellow)); // left
    canvas.drawArc(rect, 45 * rad, 90 * rad, false, ring(_green)); // bottom
    canvas.drawArc(rect, -15 * rad, 60 * rad, false, ring(_blue)); // right, under the bar

    final bar = Paint()..color = _blue;
    canvas.drawRect(
      Rect.fromLTRB(size.width * 0.5, size.height * 0.4, size.width * 0.97, size.height * 0.6),
      bar,
    );
  }

  @override
  bool shouldRepaint(_GoogleGPainter oldDelegate) => false;
}

/// A form-level error line (RN `AUTH_STYLES.errorText`).
class AuthErrorText extends StatelessWidget {
  const AuthErrorText(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m == null || m.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s4),
      child: Text(
        m,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

/// RN `useGlobalModal().showError`: a blocking message for errors that don't
/// belong to one field (no connection, server down).
Future<void> showAuthError(BuildContext context, String message) =>
    showChummeNotice(context, title: 'Something went wrong', message: message);
