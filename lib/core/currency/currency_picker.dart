import 'package:material_ui/material_ui.dart';

import 'app_currency.dart';

Future<String?> pickCurrency(BuildContext context, String selected) =>
    showDialog<String>(
      context: context,
      builder: (_) => _CurrencyPicker(selected: selected),
    );

class _CurrencyPicker extends StatefulWidget {
  const _CurrencyPicker({required this.selected});
  final String selected;
  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  String query = '';
  String normalize(String text) {
    var result = text.toLowerCase();
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ñ': 'n',
    };
    accents.forEach((key, value) => result = result.replaceAll(key, value));
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final results = AppCurrency.all
        .where(
          (c) =>
              normalize('${c.label} ${c.countries}').contains(normalize(query)),
        )
        .toList();
    return AlertDialog(
      title: const Text('Elige tu moneda'),
      content: SizedBox(
        width: 460,
        height: 440,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Buscar moneda, código o país',
              ),
              onChanged: (value) => setState(() => query = value),
            ),
            const SizedBox(height: 8),
            const Text('Latinoamérica y monedas principales primero'),
            Expanded(
              child: results.isEmpty
                  ? const Center(child: Text('No se encontraron monedas'))
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final c = results[i];
                        return ListTile(
                          title: Text(c.label),
                          subtitle: c.countries.isEmpty
                              ? null
                              : Text(c.countries),
                          trailing: c.code == widget.selected
                              ? const Icon(Icons.check)
                              : null,
                          onTap: () => Navigator.pop(context, c.code),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
