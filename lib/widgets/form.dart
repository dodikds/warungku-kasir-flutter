import 'package:flutter/material.dart';

/// Gaya formulir yang dipakai bersama halaman masuk dan pendaftaran.
const formGreen = Color(0xFF047857);
const formGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B981), formGreen]);
const formText = TextStyle(fontSize: 13.5, color: Color(0xFF475569));

InputDecoration formDecoration(String hint, {Widget? suffix, String? error, bool enabled = true}) {
  const border = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide(color: Color(0xFFE2E8E6)));
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF6B7280)),
    errorText: error,
    errorMaxLines: 3,
    suffixIcon: suffix,
    filled: true,
    fillColor: enabled ? Colors.white : const Color(0xFFEFF3F9),
    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: border.copyWith(borderSide: const BorderSide(color: formGreen, width: 1.6)),
  );
}

/// Judul kolom di atas isiannya, dengan keterangan opsional di bawah.
class LabeledField extends StatelessWidget {
  const LabeledField(this.label, this.field, {super.key, this.note, this.help});

  final String label;
  final Widget field;

  /// Keterangan tipis di samping judul.
  final String? note;
  final String? help;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(
          TextSpan(text: label, children: [if (note != null) TextSpan(text: ' $note', style: const TextStyle(fontWeight: FontWeight.w400))]),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
        ),
        const SizedBox(height: 8),
        field,
        if (help != null) ...[
          const SizedBox(height: 6),
          Text(help!, style: const TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFF64748B))),
        ],
      ]);
}

class FormLink extends StatelessWidget {
  const FormLink(this.text, {super.key, required this.onTap, this.icon});

  final String text;
  final VoidCallback? onTap;
  final Widget? icon;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: formGreen, padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 44)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[icon!, const SizedBox(width: 6)],
          Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: formGreen)),
        ]),
      );
}

/// Tombol hijau bergradasi; memudar bila [onPressed] null, kecuali saat [busy].
class GradientButton extends StatelessWidget {
  const GradientButton(this.text, {super.key, required this.onPressed, this.busy = false});

  final String text;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onPressed == null && !busy ? .5 : 1,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: formGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [BoxShadow(color: Color(0x40047857), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: FilledButton(
            onPressed: busy ? null : onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              disabledForegroundColor: Colors.white,
              shadowColor: Colors.transparent,
              minimumSize: const Size(0, 54),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(busy ? 'Memuat...' : text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      );
}
