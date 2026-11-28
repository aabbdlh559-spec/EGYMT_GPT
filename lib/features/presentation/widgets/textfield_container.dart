import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';

class TextFieldContainer extends StatelessWidget {
  final TextEditingController? controller;
  final bool? isObscureText;
  final String? hintText;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;

  const TextFieldContainer({
    Key? key,
    this.keyboardType,
    this.prefixIcon,
    this.hintText,
    this.controller,
    this.isObscureText,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return EgymtField(
      controller: controller,
      hint: hintText ?? '',
      icon: prefixIcon ?? Icons.circle,
      obscure: isObscureText == true,
      keyboardType: keyboardType,
    );
  }
}
