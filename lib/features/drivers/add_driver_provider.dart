import 'package:flutter/material.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// Creates a new `res.partner` record from the Drivers page — until now the
/// driver picker everywhere in the app (vehicles, logs) was search-only, so
/// a driver not already in Odoo couldn't be added from the mobile app at
/// all.
class AddDriverProvider extends ChangeNotifier {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController cityController = TextEditingController();

  bool isSaveLoading = false;
  bool nameError = false;

  bool get canSave => nameController.text.trim().isNotEmpty;

  /// `canSave` is derived from the name field's text, and a
  /// `TextEditingController` edit is not a provider change — so without this
  /// listener typing a name never rebuilt the form and the submit button kept
  /// its grey "incomplete" look however much you typed. Only a flip of
  /// [canSave] notifies, so the button repaints once rather than on every
  /// keystroke.
  bool _wasReadyToSave = false;

  AddDriverProvider() {
    nameController.addListener(_onNameChanged);
  }

  void _onNameChanged() {
    if (canSave == _wasReadyToSave) return;
    _wasReadyToSave = canSave;
    notifyListeners();
  }

  bool validateRequiredFields() {
    nameError = nameController.text.trim().isEmpty;
    notifyListeners();
    return !nameError;
  }

  Future<bool> createDriver() async {
    if (isSaveLoading) return false;
    if (!validateRequiredFields()) return false;

    isSaveLoading = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final Map<String, dynamic> values = {
        'name': nameController.text.trim(),
        'phone': phoneController.text.trim().isEmpty
            ? false
            : phoneController.text.trim(),
        'email': emailController.text.trim().isEmpty
            ? false
            : emailController.text.trim(),
        'city': cityController.text.trim().isEmpty
            ? false
            : cityController.text.trim(),
      };
      await odooClient({
        'model': 'res.partner',
        'method': 'create',
        'args': [values],
        'kwargs': {},
      });
      resetForm();
      return true;
    } catch (e) {
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  void resetForm() {
    nameController.clear();
    phoneController.clear();
    emailController.clear();
    cityController.clear();
    nameError = false;
    notifyListeners();
  }

  void clearOnLogout() {
    resetForm();
    isSaveLoading = false;
  }

  @override
  void dispose() {
    nameController.removeListener(_onNameChanged);
    nameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    cityController.dispose();
    super.dispose();
  }
}
