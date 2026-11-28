import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../common/widgets/google_places_address_field.dart';
import '../../models/address.dart';
import '../../services/service_locator.dart';
import '../../services/api/addresses_api_service.dart';
import '../../services/local/local_storage_service.dart';

class AddressFormScreen extends StatefulWidget {
  final Address? address; // For editing existing address

  const AddressFormScreen({super.key, this.address});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  late final AddressesApiService _addressesApiService;
  late final LocalStorageService _localStorage;
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  final _searchController = TextEditingController(); // place search only; not saved

  late final TextEditingController _fullNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressLine1Controller;
  late final TextEditingController _addressLine2Controller;
  late final TextEditingController _cityController;
  late final TextEditingController _stateController;
  late final TextEditingController _pincodeController;
  late final TextEditingController _landmarkController;

  String _selectedAddressType = 'home';
  bool _isDefault = false;
  bool _isSaving = false;

  final List<String> _addressTypes = ['home', 'office', 'other'];

  @override
  void initState() {
    super.initState();
    _addressesApiService = getIt<AddressesApiService>();
    _localStorage = getIt<LocalStorageService>();

    final existingAddress = widget.address;

    _fullNameController = TextEditingController(text: existingAddress?.fullName ?? '');
    _phoneController = TextEditingController(text: existingAddress?.phoneNumber ?? '');
    _addressLine1Controller = TextEditingController(text: existingAddress?.addressLine1 ?? '');
    _addressLine2Controller = TextEditingController(text: existingAddress?.addressLine2 ?? '');
    _cityController = TextEditingController(text: existingAddress?.city ?? '');
    _stateController = TextEditingController(text: existingAddress?.state ?? '');
    _pincodeController = TextEditingController(text: existingAddress?.pincode ?? '');
    _landmarkController = TextEditingController(text: existingAddress?.landmark ?? '');

    _selectedAddressType = existingAddress?.addressType ?? 'home';
    _isDefault = existingAddress?.isDefault ?? false;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _addressLine1Controller.dispose();
    _addressLine2Controller.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    _landmarkController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _saveAddress() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final address = Address(
        id: widget.address?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
        fullName: _fullNameController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        addressLine1: _addressLine1Controller.text.trim(),
        addressLine2: _addressLine2Controller.text.trim().isEmpty ? null : _addressLine2Controller.text.trim(),
        city: _cityController.text.trim(),
        state: _stateController.text.trim(),
        country: 'India', // Default to India, can be made configurable
        pincode: _pincodeController.text.trim(),
        landmark: _landmarkController.text.trim().isEmpty ? null : _landmarkController.text.trim(),
        isDefault: _isDefault,
        addressType: _selectedAddressType,
        createdAt: widget.address?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // Save to backend
      final userId = _localStorage.getString('user_id') ?? (throw StateError('Please sign in again'));
      final result = widget.address != null
          ? await _addressesApiService.updateAddress(
              addressId: widget.address!.id ?? '',
              userId: userId,
              label: '${address.fullName} - ${address.addressType}',
              fullName: address.fullName,
              phoneNumber: address.phoneNumber,
              addressLine1: address.addressLine1,
              addressLine2: address.addressLine2,
              city: address.city,
              state: address.state,
              postalCode: address.pincode,
              addressType: address.addressType,
              isDefault: address.isDefault,
            )
          : await _addressesApiService.createAddress(
              userId: userId,
              label: '${address.fullName} - ${address.addressType}',
              fullName: address.fullName,
              phoneNumber: address.phoneNumber,
              addressLine1: address.addressLine1,
              addressLine2: address.addressLine2,
              city: address.city,
              state: address.state,
              postalCode: address.pincode,
              addressType: address.addressType,
              isDefault: address.isDefault,
            );

      if (!result['success']) {
        throw Exception(result['error'] ?? 'Failed to save address');
      }

      if (mounted) {
        Navigator.of(context).pop(address);
      }
    } catch (e) {
      if (mounted) {
        showAmToast(context, 'Could not save the address. Please try again.', tone: AmTone.danger);
      }
    } finally {
      setState(() {
        _isSaving = false;
      });
    }
  }

  static const _states = [
    'Andaman and Nicobar Islands', 'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chandigarh', 'Chhattisgarh',
    'Dadra and Nagar Haveli and Daman and Diu', 'Delhi', 'Goa', 'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jammu and Kashmir',
    'Jharkhand', 'Karnataka', 'Kerala', 'Ladakh', 'Lakshadweep', 'Madhya Pradesh', 'Maharashtra', 'Manipur', 'Meghalaya',
    'Mizoram', 'Nagaland', 'Odisha', 'Puducherry', 'Punjab', 'Rajasthan', 'Sikkim', 'Tamil Nadu', 'Telangana', 'Tripura',
    'Uttar Pradesh', 'Uttarakhand', 'West Bengal',
  ];

  static const _gap = SizedBox(height: 14);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: Text(widget.address == null ? 'New address' : 'Edit address',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: B.ink)),
        centerTitle: true,
        backgroundColor: B.bg,
        surfaceTintColor: B.bg,
        foregroundColor: B.ink,
        elevation: 0,
        leading: IconButton(tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: B.ink),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 2, bottom: 6),
                      child: Text('Search your area', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: B.ink2)),
                    ),
                    GooglePlacesAddressField(
                      addressController: _searchController,
                      cityController: _cityController,
                      stateController: _stateController,
                      zipController: _pincodeController,
                      label: '',
                      hint: 'e.g. Lalpur, Ranchi',
                      onAddressSelected: () {
                        if (mounted) setState(() {});
                      },
                    ),
                    _gap,
                    AmField(
                      label: 'House / flat, street',
                      controller: _addressLine1Controller,
                      hint: 'House/flat no., building, street',
                      textCapitalization: TextCapitalization.words,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Address line 1 is required';
                        }
                        return null;
                      },
                    ),
                    _gap,
                    AmField(
                      label: 'Area / colony (optional)',
                      controller: _addressLine2Controller,
                      hint: 'Street, area, colony',
                      textCapitalization: TextCapitalization.words,
                    ),
                    _gap,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: AmField(
                            label: 'City',
                            controller: _cityController,
                            textCapitalization: TextCapitalization.words,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'City is required';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AmField(
                            label: 'PIN code',
                            controller: _pincodeController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'PIN code is required';
                              }
                              if (value.trim().length != 6) {
                                return 'PIN code has 6 digits';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    _gap,
                    FormField<String>(
                      validator: (_) => _stateController.text.trim().isEmpty ? 'State is required' : null,
                      builder: (field) => AmSelect<String>(
                        label: 'State',
                        value: _stateController.text.trim().isEmpty ? null : _stateController.text.trim(),
                        options: _states,
                        labelOf: (s) => s,
                        hint: 'Select state',
                        errorText: field.errorText,
                        onChanged: (s) {
                          setState(() => _stateController.text = s);
                          field.didChange(s);
                        },
                      ),
                    ),
                    _gap,
                    AmField(
                      label: 'Landmark (optional)',
                      controller: _landmarkController,
                      hint: 'Nearby landmark',
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    const SizedBox(height: 20),
                    const Padding(
                      padding: EdgeInsets.only(left: 2, bottom: 6),
                      child: Text('Contact', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: B.mute)),
                    ),
                    AmField(
                      label: 'Full name',
                      controller: _fullNameController,
                      textCapitalization: TextCapitalization.words,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Full name is required';
                        }
                        return null;
                      },
                    ),
                    _gap,
                    AmField(
                      label: 'Phone number',
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Phone number is required';
                        }
                        if (value.trim().length < 10) {
                          return 'Enter a valid phone number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    AmSegmented<String>(
                      options: [for (final t in _addressTypes) (t, _getAddressTypeDisplayName(t))],
                      value: _selectedAddressType,
                      onChanged: (t) => setState(() => _selectedAddressType = t),
                    ),
                    const SizedBox(height: 12),
                    AmGroup(children: [
                      SwitchListTile(
                        value: _isDefault,
                        onChanged: (value) => setState(() => _isDefault = value),
                        activeThumbColor: Colors.white,
                        activeTrackColor: B.red,
                        title: const Text('Set as default', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
                        subtitle: const Text('Use this address for deliveries', style: TextStyle(fontSize: 12, color: B.mute)),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            AmDock(white: true, children: [
              AmButton(
                widget.address == null ? 'Save address' : 'Update address',
                loading: _isSaving,
                onPressed: _isSaving ? null : _saveAddress,
              ),
            ]),
          ],
        ),
      ),
    );
  }

  String _getAddressTypeDisplayName(String type) {
    switch (type) {
      case 'home':
        return 'Home';
      case 'office':
        return 'Office';
      case 'other':
        return 'Other';
      default:
        return 'Other';
    }
  }
}
