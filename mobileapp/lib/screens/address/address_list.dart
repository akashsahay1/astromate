import 'package:material_ui/material_ui.dart';
import '../../common/design/brand.dart';
import '../../common/design/am_widgets.dart';
import '../../models/address.dart';
import '../../services/service_locator.dart';
import '../../services/local/local_storage_service.dart';
import '../../services/api/addresses_api_service.dart';
import 'address_form.dart';

class AddressListScreen extends StatefulWidget {
  final bool isSelectionMode;

  const AddressListScreen({
    super.key,
    this.isSelectionMode = true,
  });

  @override
  State<AddressListScreen> createState() => _AddressListScreenState();
}

class _AddressListScreenState extends State<AddressListScreen> {
  late final LocalStorageService _localStorage;
  late final AddressesApiService _addressesApiService;
  
  List<Address> _addresses = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _localStorage = getIt<LocalStorageService>();
    _addressesApiService = getIt<AddressesApiService>();
    _loadAddresses();
  }

  Future<void> _loadAddresses() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Load addresses from API
      final userId = _localStorage.getString('user_id') ?? (throw StateError('Please sign in again'));
      final result = await _addressesApiService.getAddresses(userId);
      
      if (result['success']) {
        _addresses = result['addresses'] as List<Address>;
      } else {
        debugPrint('Failed to load addresses: ${result['error']}');
        _addresses = [];
        if (mounted) showAmToast(context, 'Could not load your addresses', tone: AmTone.danger);
      }
    } catch (e) {
      debugPrint('Error loading addresses: $e');
      _addresses = [];
      if (mounted) showAmToast(context, 'Could not load your addresses', tone: AmTone.danger);
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _addNewAddress() async {
    final newAddress = await Navigator.push<Address>(
      context,
      MaterialPageRoute(
        builder: (context) => const AddressFormScreen(),
      ),
    );

    if (newAddress != null) {
      setState(() {
        _addresses.add(newAddress);
      });
      await _saveAddresses();
    }
  }

  Future<void> _editAddress(Address address) async {
    final updatedAddress = await Navigator.push<Address>(
      context,
      MaterialPageRoute(
        builder: (context) => AddressFormScreen(address: address),
      ),
    );

    if (updatedAddress != null) {
      setState(() {
        final index = _addresses.indexWhere((a) => a.id == address.id);
        if (index >= 0) {
          _addresses[index] = updatedAddress;
        }
      });
      await _saveAddresses();
    }
  }

  Future<void> _deleteAddress(Address address) async {
    final result = await amConfirm(
      context,
      title: 'Delete address?',
      message: 'This ${address.addressTypeDisplayName.toLowerCase()} address will be removed.',
      confirm: 'Delete',
      destructive: true,
      icon: Icons.delete_outline,
    );

    if (result && mounted) {
      setState(() {
        _addresses.removeWhere((a) => a.id == address.id);
      });
      await _saveAddresses();
    }
  }

  Future<void> _setAsDefault(Address address) async {
    setState(() {
      // Remove default from all addresses
      for (int i = 0; i < _addresses.length; i++) {
        _addresses[i] = _addresses[i].copyWith(isDefault: false);
      }
      
      // Set selected address as default
      final index = _addresses.indexWhere((a) => a.id == address.id);
      if (index >= 0) {
        _addresses[index] = _addresses[index].copyWith(isDefault: true);
      }
    });
    
    await _saveAddresses();
    
    if (mounted) {
      showAmToast(context, 'Default address updated', tone: AmTone.success);
    }
  }

  Future<void> _saveAddresses() async {
    try {
      // Save to local storage
      // In production, sync with backend
      final addressesJson = _addresses.map((a) => a.toJson()).toList().toString();
      await _localStorage.saveString('user_addresses', addressesJson);
    } catch (e) {
      debugPrint('Error saving addresses: $e');
    }
  }

  void _selectAddress(Address address) {
    Navigator.of(context).pop(address);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: Text(
          widget.isSelectionMode ? 'Select address' : 'Addresses',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: B.ink),
        ),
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: B.red))
          : _addresses.isEmpty
              ? _buildEmptyState()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    for (final a in _addresses) ...[_buildAddressCard(a), const SizedBox(height: 10)],
                    const SizedBox(height: 4),
                    AmButton('Add new address', kind: AmButtonKind.outline, icon: const Icon(Icons.add), onPressed: _addNewAddress),
                  ],
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: AmEmpty(
        icon: Icons.location_on_outlined,
        title: 'No addresses yet',
        text: 'Add your first address to get started',
        action: AmButton('Add address', expand: false, icon: const Icon(Icons.add), onPressed: _addNewAddress),
      ),
    );
  }

  Widget _buildAddressCard(Address address) {
    return Material(
      color: B.surface,
      borderRadius: BorderRadius.circular(B.rCard),
      child: InkWell(
        borderRadius: BorderRadius.circular(B.rCard),
        onTap: widget.isSelectionMode ? () => _selectAddress(address) : null,
        child: Ink(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(B.rCard), boxShadow: B.sh1),
          padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                button: true,
                selected: address.isDefault,
                label: address.isDefault ? 'Default address' : 'Set as default',
                child: GestureDetector(
                  onTap: address.isDefault ? null : () => _setAsDefault(address),
                  child: Container(
                    width: 20,
                    height: 20,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: address.isDefault ? B.red : B.faint, width: address.isDefault ? 6 : 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(address.addressTypeDisplayName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink)),
                      if (address.isDefault) ...[const SizedBox(width: 6), const AmBadge('Default')],
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      '${address.fullName} · ${address.phoneNumber}',
                      style: const TextStyle(fontSize: 12.5, color: B.ink2),
                    ),
                    const SizedBox(height: 2),
                    Text(address.fullAddress, style: const TextStyle(fontSize: 12.5, color: B.mute, height: 1.4)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 20, color: B.faint),
                tooltip: 'Address options',
                onSelected: (value) {
                  switch (value) {
                    case 'edit':
                      _editAddress(address);
                      break;
                    case 'delete':
                      _deleteAddress(address);
                      break;
                    case 'default':
                      _setAsDefault(address);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(children: [Icon(Icons.edit_outlined, size: 18, color: B.ink), SizedBox(width: 8), Text('Edit')]),
                  ),
                  if (!address.isDefault)
                    const PopupMenuItem(
                      value: 'default',
                      child: Row(children: [Icon(Icons.check_circle_outline, size: 18, color: B.ink), SizedBox(width: 8), Text('Set as default')]),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(children: [Icon(Icons.delete_outline, size: 18, color: B.red), SizedBox(width: 8), Text('Delete', style: TextStyle(color: B.red))]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
