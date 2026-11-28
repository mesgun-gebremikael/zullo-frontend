import 'models/profile_choices.dart';
import 'l10n/localization.dart';
import 'services/auth_service.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'services/auth_storage.dart';
import 'services/photo_service.dart';
import 'services/account_session.dart';
import 'main_navigation.dart';
import 'welcome_page.dart';

class CreateProfilePage extends StatefulWidget {
  const CreateProfilePage({super.key});

  @override
  State<CreateProfilePage> createState() => _CreateProfilePageState();
}

class _CreateProfilePageState extends State<CreateProfilePage> {
  final int _photoGeneration = AccountSession.generation;
  final _displayName = TextEditingController();
  final _age = TextEditingController(text: "24");
  final _gender = TextEditingController(text: "Man");
  final _bio = TextEditingController(
    text: "",
  );

  String _selectedIntention = "Relationship";
  String _selectedReligion = "";

  final ImagePicker _picker = ImagePicker();

  final List<String> _photoUrls = [];
  bool _isUploadingImage = false;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _displayName.dispose();
    _age.dispose();
    _gender.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadImage() async {
    if (_isUploadingImage ||
        _isLoading ||
        _photoUrls.length >= 6 ||
        !AccountSession.isCurrent(_photoGeneration)) {
      return;
    }
    setState(() {
      _isUploadingImage = true;
      _error = null;
    });
    try {
      final picked = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 82,
          maxWidth: 1920,
          maxHeight: 1920);
      if (picked == null ||
          !mounted ||
          !AccountSession.isCurrent(_photoGeneration)) {
        return;
      }
      final url = await PhotoService().uploadFile(File(picked.path));
      if (!mounted || !AccountSession.isCurrent(_photoGeneration)) return;
      setState(() {
        if (!_photoUrls.contains(url)) _photoUrls.add(url);
      });
    } on PhotoUploadException catch (error) {
      if (mounted && AccountSession.isCurrent(_photoGeneration)) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && AccountSession.isCurrent(_photoGeneration)) {
        setState(() =>
            _error = 'Kunde inte välja eller ladda upp bilden. Försök igen.');
      }
    } finally {
      if (mounted && AccountSession.isCurrent(_photoGeneration)) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  Future<void> _saveProfile() async {
    if (_isLoading ||
        _isUploadingImage ||
        !AccountSession.isCurrent(_photoGeneration)) {
      return;
    }
    final name = _displayName.text.trim();
    final age = int.tryParse(_age.text.trim()) ?? 0;
    final gender = _gender.text.trim();
    final bio = _bio.text.trim();

    if (name.isEmpty || age < 18 || gender.isEmpty) {
      setState(() {
        _error = "Fyll i namn, kön och ålder (18+).";
      });
      return;
    }

    if (_photoUrls.length < 2) {
      setState(() {
        _error = "Lägg till minst 2 bilder.";
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    const lat = 59.3293;
    const lng = 18.0686;
    const countryCode = "SE";

    final body = {
      "displayName": name,
      "age": age,
      "gender": gender,
      "bio": bio,
      "intention": _selectedIntention,
      "religion": _selectedReligion,
      "workout": "Sometimes",
      "smoking": "No",
      "pets": "Want",
      "interests": ["Musik", "Resor"],
      "photoUrls": _photoUrls,
      "lat": lat,
      "lng": lng,
      "countryCode": countryCode,
    };

    try {
      final token = await AuthStorage().getToken();

      if (token == null || token.isEmpty) {
        if (!mounted) return;
        setState(() {
          _error = "Du är inte inloggad. Logga in igen.";
          _isLoading = false;
        });
        return;
      }

      final res = await http.post(
        Uri.parse("${AuthService.baseApiUrl}/me/profile"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
        body: jsonEncode(body),
      );

      if (!mounted) return;

      if (res.statusCode == 200 || res.statusCode == 201) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MainNavigation()),
          (route) => false,
        );
        return;
      }

      if (res.statusCode == 401) {
        setState(() {
          _error = "Din inloggning har gått ut. Logga in igen.";
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _error = 'Kunde inte bekräfta begäran. Försök igen.';
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Kunde inte ansluta. Kontrollera internet och försök igen.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.createProfile),
        actions: [
          TextButton(
            onPressed: () async {
              await AuthStorage().clearAuth();

              if (!context.mounted) return;

              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const WelcomePage()),
                (route) => false,
              );
            },
            child: Text(context.l10n.logOut),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.l10n.quickProfile,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _displayName,
              decoration: InputDecoration(labelText: context.l10n.displayName),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _age,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: context.l10n.age),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _gender,
              decoration: InputDecoration(
                labelText: context.l10n.genderForExampleManOrWoman,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedIntention,
              decoration: InputDecoration(
                labelText: context.l10n.whatAreYouLookingFor,
              ),
              items: intentionOptions.entries
                  .map((option) => DropdownMenuItem(
                      value: option.key, child: Text(context.tr(option.value))))
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedIntention = value;
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedReligion,
              decoration: InputDecoration(
                labelText: context.l10n.religion,
              ),
              items: [
                DropdownMenuItem(value: '', child: Text(context.l10n.skip)),
                ...religionOptions.entries.map((option) => DropdownMenuItem(
                    value: option.key, child: Text(context.tr(option.value))))
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedReligion = value;
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bio,
              maxLines: 3,
              decoration: InputDecoration(labelText: context.l10n.aboutMe),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: _isUploadingImage ? null : _pickAndUploadImage,
                child: _isUploadingImage
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.l10n.addAPhotoFromYourGallery),
              ),
            ),
            const SizedBox(height: 12),
            if (_photoUrls.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _photoUrls.map((url) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      url,
                      width: 90,
                      height: 120,
                      fit: BoxFit.cover,
                    ),
                  );
                }).toList(),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                context.tr(_error!,
                    fallback:
                        context.l10n.yourRequestCouldNotBeConfirmedTryAgain),
                style: const TextStyle(color: Colors.red),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed:
                    (_isLoading || _isUploadingImage) ? null : _saveProfile,
                child: _isLoading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.l10n.saveAndContinue),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
