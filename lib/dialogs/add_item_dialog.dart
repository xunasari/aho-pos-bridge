import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/local_admin_menu_service.dart';

class AddItemDialog extends StatefulWidget {
  const AddItemDialog({super.key});
  @override
  State<AddItemDialog> createState() => _AddItemDialogState();
}

class _AddItemDialogState extends State<AddItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController nameController = TextEditingController();
  final TextEditingController normalPriceController = TextEditingController();
  final TextEditingController specialPriceController = TextEditingController();
  final TextEditingController vipPriceController = TextEditingController();
  final ImagePicker picker = ImagePicker();
  String imagePath = "";
  String? categoryId;

  List<Map<String, dynamic>> categories = [];
  Future<void> pickImage() async {
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() {
        imagePath = image.path;
      });
    }
  }

  Future<void> loadCategories() async {
    try {
      final data = await LocalAdminMenuService.loadMenu();
      if (!mounted) return;
      setState(() {
        categories = data.categories;
        if (categories.isNotEmpty) {
          categoryId = categories.first['id']?.toString();
        }
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load local categories: $error')),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    loadCategories();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Add New Item",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: pickImage,
                child: CircleAvatar(
                  radius: 60,
                  backgroundColor: Colors.grey.shade300,
                  backgroundImage: imagePath.isNotEmpty ? FileImage(File(imagePath)) : null,
                  child: imagePath.isEmpty ? const Icon(Icons.camera_alt, size: 40) : null,
                ),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: pickImage,
                icon: const Icon(Icons.photo),
                label: const Text("اضافه صورة"),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: "اسم عنصر",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextFormField(
                controller: normalPriceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "السعر العادي",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 15),

              TextFormField(
                controller: specialPriceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "السعر الخاص",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 15),

              TextFormField(
                controller: vipPriceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "سعر VIP",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              DropdownButtonFormField<String>(
                initialValue: categoryId,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: categories.map((cat) {
                  return DropdownMenuItem<String>(value: cat['id'], child: Text(cat['name']));
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    categoryId = value;
                  });
                },
              ),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (nameController.text.isEmpty) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text("Please enter item name")));
                      return;
                    }
                    if (normalPriceController.text.isEmpty ||
                        specialPriceController.text.isEmpty ||
                        vipPriceController.text.isEmpty) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text("Please enter all prices")));
                      return;
                    }

                    try {
                      String? imageUrl;

                    if (imagePath.isNotEmpty) {
                      imageUrl = await LocalAdminMenuService.uploadMenuImage(imagePath);
                    }

                    await LocalAdminMenuService.addItem(
                      categoryId: categoryId ?? '',
                      name: nameController.text.trim(),
                      priceNormal: double.parse(normalPriceController.text),
                      priceSpecial: double.parse(specialPriceController.text),
                      priceVip: double.parse(vipPriceController.text),
                      imageUrl: imageUrl,
                    );
                      print("Item added successfully");

                      if (mounted) {
                        Navigator.pop(context, true);
                      }
                    } catch (error) {
                      if (!mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Could not save the item or upload its image: $error',
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text("خزن"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
