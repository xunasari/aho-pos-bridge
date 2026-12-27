import 'package:flutter/material.dart';

class PriceSelector extends StatelessWidget {
  final String title;
  final double price;
  final int count;
  final bool showPrice;

  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const PriceSelector({
    super.key,
    required this.title,
    required this.price,
    required this.count,
    required this.onAdd,
    required this.onRemove,
    this.showPrice = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: const Color(0xFFEAE5DF)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 2),
                if (showPrice)
                  Text(
                    "${price.toStringAsFixed(0)} IQD",
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
          ),

          IconButton.filledTonal(
            onPressed: count > 0 ? onRemove : null,
            icon: const Icon(Icons.remove),
            tooltip: 'تقليل الكمية',
          ),

          SizedBox(
            width: 42,
            child: Center(
              child: Text(
                count.toString(),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
          ),

          IconButton.filled(onPressed: onAdd, icon: const Icon(Icons.add), tooltip: 'إضافة'),
        ],
      ),
    );
  }
}
