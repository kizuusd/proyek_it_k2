import 'package:flutter/material.dart';
import '../constants.dart';
import '../services/inventory_service.dart';

/// Field pemilih barang yang mendukung pencarian berdasarkan nama/kode barang
/// dan filter kategori di dalam modal tanpa harus menggulir panjang.
class SearchableProductPickerField extends StatelessWidget {
  final List<ProductItem> products;
  final ProductItem selectedProduct;
  final ValueChanged<ProductItem> onSelected;
  final String labelText;

  const SearchableProductPickerField({
    Key? key,
    required this.products,
    required this.selectedProduct,
    required this.onSelected,
    this.labelText = 'Pilih Barang',
  }) : super(key: key);

  Future<void> _openSearchDialog(BuildContext context) async {
    final searchCtrl = TextEditingController();
    String selectedCategory = 'Semua';

    final categories = <String>{
      'Semua',
      ...products
          .map((p) => p.kategori.trim())
          .where((k) => k.isNotEmpty),
    }.toList();

    final picked = await showDialog<ProductItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final query = searchCtrl.text.trim().toLowerCase();
          final filtered = products.where((p) {
            if (selectedCategory != 'Semua' &&
                p.kategori.toLowerCase() != selectedCategory.toLowerCase()) {
              return false;
            }
            if (query.isNotEmpty) {
              final matchName = p.namaBarang.toLowerCase().contains(query);
              final matchCat = p.kategori.toLowerCase().contains(query);
              final matchCode = p.kodeBarang.toLowerCase().contains(query);
              return matchName || matchCat || matchCode;
            }
            return true;
          }).toList();

          return Dialog(
            backgroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500, maxHeight: 560),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.search_rounded,
                            color: Color(0xFF047857)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            labelText,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: kTextColor,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Cari nama barang atau kategori...',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        suffixIcon: searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  searchCtrl.clear();
                                  setDialogState(() {});
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: categories.map((cat) {
                          final active = selectedCategory == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(cat,
                                  style: const TextStyle(fontSize: 11.5)),
                              selected: active,
                              onSelected: (_) => setDialogState(
                                  () => selectedCategory = cat),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: filtered.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Center(
                                child: Text(
                                  'Barang tidak ditemukan.',
                                  style: TextStyle(
                                      fontSize: 13, color: kSecondaryColor),
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, index) {
                                final item = filtered[index];
                                final isSelected =
                                    item.id == selectedProduct.id;
                                return ListTile(
                                  dense: true,
                                  selected: isSelected,
                                  selectedTileColor: const Color(0xFFECFDF5),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                  leading: ProductThumbnailWidget(
                                    fotoUrl: item.fotoUrl,
                                    namaBarang: item.namaBarang,
                                    kategori: item.kategori,
                                    size: 36,
                                    borderRadius: 8,
                                  ),
                                  title: Text(
                                    item.namaBarang,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: kTextColor,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${item.kategori} • ${item.satuan} • ${item.formattedHarga}',
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        color: kSecondaryColor),
                                  ),
                                  trailing: isSelected
                                      ? const Icon(Icons.check_circle,
                                          color: Color(0xFF047857), size: 20)
                                      : null,
                                  onTap: () => Navigator.pop(ctx, item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    if (picked != null) {
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openSearchDialog(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: labelText,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(
          '${selectedProduct.namaBarang} (${selectedProduct.kategori} • ${selectedProduct.satuan} • ${selectedProduct.formattedHarga})',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: kTextColor),
        ),
      ),
    );
  }
}
