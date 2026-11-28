import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';

typedef TabClickListener = Function(int index);

/// Segmented control for Groups / Users / Profile.
class CustomTabBar extends StatelessWidget {
  final TabClickListener tabClickListener;
  final int index;

  final List<String> labels;

  const CustomTabBar({Key? key, this.index = 0, required this.tabClickListener, required this.labels})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: egSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: egBorder),
      ),
      child: Row(
        children: List.generate(
          labels.length,
          (i) => Expanded(
            child: TabBarCustomButton(
              text: labels[i],
              selected: index == i,
              onTap: () => tabClickListener(i),
            ),
          ),
        ),
      ),
    );
  }
}

class TabBarCustomButton extends StatelessWidget {
  final String text;
  final bool selected;
  final VoidCallback onTap;

  const TabBarCustomButton({
    Key? key,
    this.text = "",
    this.selected = false,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: AnimatedContainer(
          duration: Duration(milliseconds: 200),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? egOrange : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.black : egMuted,
            ),
          ),
        ),
      ),
    );
  }
}
