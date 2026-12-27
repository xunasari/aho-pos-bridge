import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/local_admin_menu_service.dart';
import '../services/local_menu_service.dart';

class EditItemDialog extends StatefulWidget {
  final Map<String, dynamic> item;

  const EditItemDialog({
    super.key,
    required this.item,
  });

  

  @override
  State<EditItemDialog> createState() => _EditItemDialogState();
}

class _EditItemDialogState extends State<EditItemDialog> {
  final _formKey = GlobalKey<FormState>();

  final ImagePicker picker = ImagePicker();

  late TextEditingController nameController;
  late TextEditingController normalPriceController;
  late TextEditingController specialPriceController;
  late TextEditingController vipPriceController;

  String imagePath = "";
  String? imageUrl;
  String? categoryId;

  List<Map<String, dynamic>> categories = [];

  Future<void> loadCategories() async {
  try {
    final data = await LocalAdminMenuService.loadMenu();
    if (!mounted) return;
    setState(() {
      categories = data.categories;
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

  nameController =
      TextEditingController(text: widget.item['name']);

  normalPriceController =
      TextEditingController(
    text: widget.item['price_normal'].toString(),
  );

  specialPriceController =
      TextEditingController(
    text: widget.item['price_special'].toString(),
  );

  vipPriceController =
      TextEditingController(
    text: widget.item['price_vip'].toString(),
  );

  imageUrl = widget.item['image_url'];

  categoryId = widget.item['category_id'];

  loadCategories();
}

Future<void> pickImage() async {
  final XFile? image =
      await picker.pickImage(source: ImageSource.gallery);

  if (image != null) {
    setState(() {
      imagePath = image.path;
    });
  }
}
@override
Widget build(BuildContext context) {
  return Dialog(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [

            const Text(
              "Edit Item",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 20),

            GestureDetector(
              onTap: pickImage,
              child: CircleAvatar(
                radius: 60,
                backgroundColor: Colors.grey.shade300,

                backgroundImage: imagePath.isNotEmpty
                    ? FileImage(File(imagePath))
                    : (imageUrl != null && imageUrl!.isNotEmpty)
                        ? NetworkImage(LocalMenuService.resolveImageUrl(imageUrl!) ?? imageUrl!)
                        : null,

                child: imagePath.isEmpty &&
                        (imageUrl == null || imageUrl!.isEmpty)
                    ? const Icon(
                        Icons.camera_alt,
                        size: 40,
                      )
                    : null,
              ),
            ),

            const SizedBox(height: 10),

            TextButton.icon(
              onPressed: pickImage,
              icon: const Icon(Icons.photo),
              label: const Text("Change Image"),
            ),

            const SizedBox(height: 20),

            TextFormField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: "Item Name",
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: normalPriceController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Normal Price",
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: specialPriceController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Special Price",
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: vipPriceController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "VIP Price",
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 15),

            DropdownButtonFormField<String>(
              initialValue: categoryId,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
              ),
              items: categories.map((cat) {
                return DropdownMenuItem<String>(
                  value: cat['id'],
                  child: Text(cat['name']),
                );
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
                child: const Text("Save Changes"),
                 onPressed: () async {

      if (nameController.text.isEmpty ||
          normalPriceController.text.isEmpty ||
          specialPriceController.text.isEmpty ||
          vipPriceController.text.isEmpty) {

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Please fill all fields"),
          ),
        );

        return;
      }

      try {
        String? newImageUrl = imageUrl;

      if (imagePath.isNotEmpty) {

        newImageUrl = await LocalAdminMenuService.uploadMenuImage(imagePath);
      }

      await LocalAdminMenuService.updateItem(
        itemId: widget.item['id'].toString(),
        categoryId: categoryId ?? '',
        name: nameController.text.trim(),
        priceNormal: double.parse(normalPriceController.text),
        priceSpecial: double.parse(specialPriceController.text),
        priceVip: double.parse(vipPriceController.text),
        imageUrl: newImageUrl,
      );

        if (mounted) {
          Navigator.pop(
            context,
            true,
          );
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
  ),
),
        ]
          ),
        ),
      ),
    );
  }
}
