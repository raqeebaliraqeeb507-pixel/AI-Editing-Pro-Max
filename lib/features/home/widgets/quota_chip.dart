import 'package:flutter/material.dart';
class QuotaChip extends StatelessWidget {
  final VoidCallback onTap;
  const QuotaChip({super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => ActionChip(label: const Text('2 Free Trials'), onPressed: onTap);
}
