import 'package:material_ui/material_ui.dart';
import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../design/brand.dart';
import '../../config/config.dart';

/// Reusable Google Places Address Field with autocomplete
/// Automatically fills city, state, country, and zip code when an address is selected
class GooglePlacesAddressField extends StatefulWidget {
  final TextEditingController addressController;
  final TextEditingController? cityController;
  final TextEditingController? stateController;
  final TextEditingController? countryController;
  final TextEditingController? zipController;
  final String label;
  final String hint;
  final String? Function(String?)? validator;
  final bool enabled;
  final int maxLines;
  final FocusNode? focusNode;
  final VoidCallback? onAddressSelected;
  final bool restrictToCountry;
  final String countryCode;
  /// Suggest cities/towns only (birth place, panchang city) instead of street addresses.
  final bool citiesOnly;
  /// Called with the picked place's coordinates.
  final void Function(double lat, double lng)? onLocation;

  const GooglePlacesAddressField({
    super.key,
    required this.addressController,
    this.cityController,
    this.stateController,
    this.countryController,
    this.zipController,
    this.label = 'Address',
    this.hint = 'Enter address',
    this.validator,
    this.enabled = true,
    this.maxLines = 1,
    this.focusNode,
    this.onAddressSelected,
    this.restrictToCountry = true,
    this.countryCode = 'in',
    this.citiesOnly = false,
    this.onLocation,
  });

  @override
  State<GooglePlacesAddressField> createState() => _GooglePlacesAddressFieldState();
}

class _GooglePlacesAddressFieldState extends State<GooglePlacesAddressField> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  List<Map<String, dynamic>> _predictions = [];
  bool _isLoading = false;
  Timer? _debounceTimer;
  FocusNode? _internalFocusNode;
  bool _isSelecting = false;
  // One Places session per search-and-pick, so the keystrokes and the details call are billed as one session.
  String _session = const Uuid().v4();
  int _reqId = 0; // drops late autocomplete responses

  FocusNode get _focusNode => widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    widget.addressController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _removeOverlay();
    _focusNode.removeListener(_onFocusChange);
    widget.addressController.removeListener(_onTextChanged);
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (!_isSelecting) {
          _removeOverlay();
        }
      });
    }
  }

  void _onTextChanged() {
    if (_isSelecting) return;

    final text = widget.addressController.text;
    debugPrint('📍 Address text changed: "$text" (length: ${text.length})');

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      _searchPlaces(text);
    });
  }

  Future<void> _searchPlaces(String query) async {
    if (query.length < 3 || !Config.enableGooglePlaces || Config.googleMapsApiKey.isEmpty) {
      _reqId++;
      if (_isLoading) setState(() => _isLoading = false);
      _removeOverlay();
      return;
    }

    final reqId = ++_reqId;
    setState(() {
      _isLoading = true;
    });

    try {
      // Places API (New): the legacy API can't be enabled on new Google Cloud projects
      final response = await http.post(
        Uri.parse('https://places.googleapis.com/v1/places:autocomplete'),
        headers: {'Content-Type': 'application/json', 'X-Goog-Api-Key': Config.googleMapsApiKey},
        body: json.encode({
          'input': query,
          'sessionToken': _session,
          if (widget.restrictToCountry) 'includedRegionCodes': [widget.countryCode],
          if (widget.citiesOnly) 'includedPrimaryTypes': ['(cities)'],
        }),
      );
      debugPrint('📍 Places API response status: ${response.statusCode}');

      if (reqId != _reqId) return; // a newer search is running
      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        // Map to the legacy shape the rest of this widget uses: {description, place_id}
        final predictions = [
          for (final s in (data['suggestions'] as List? ?? []))
            if (s['placePrediction'] != null)
              {
                'description': s['placePrediction']['text']?['text'] ?? '',
                'place_id': s['placePrediction']['placeId'],
                // the list shows main/secondary text, as the legacy API returned
                'structured_formatting': {
                  'main_text': s['placePrediction']['structuredFormat']?['mainText']?['text'] ?? s['placePrediction']['text']?['text'] ?? '',
                  'secondary_text': s['placePrediction']['structuredFormat']?['secondaryText']?['text'] ?? '',
                },
              },
        ];
        debugPrint('📍 Places predictions: ${predictions.length}');
        if (mounted) {
          setState(() => _predictions = predictions);
          predictions.isEmpty ? _removeOverlay() : _showOverlay();
        }
      } else {
        debugPrint('📍 Places API error: ${data['error']?['message'] ?? response.statusCode}');
        _removeOverlay();
      }
    } catch (e) {
      debugPrint('📍 Error searching places: $e');
    } finally {
      if (mounted && reqId == _reqId) setState(() => _isLoading = false);
    }
  }

  void _showOverlay() {
    _removeOverlay();

    if (_predictions.isEmpty || !mounted) return;

    final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null) return;

    final size = renderBox.size;

    final overlayWidth = size.width;

    _overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        width: overlayWidth,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 4),
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxHeight: 180),
              decoration: BoxDecoration(
                color: B.surface,
                borderRadius: BorderRadius.circular(B.rField),
                boxShadow: B.sh1,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(B.rField),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: _predictions.length,
                  itemBuilder: (context, index) {
                    final prediction = _predictions[index];
                    final mainText = prediction['structured_formatting']?['main_text'] ?? '';
                    final secondaryText = prediction['structured_formatting']?['secondary_text'] ?? '';

                    return InkWell(
                      onTap: () => _selectPrediction(prediction),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          border: index < _predictions.length - 1 ? const Border(bottom: BorderSide(color: B.line)) : null,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              color: B.mute,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mainText,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: B.ink),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (secondaryText.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      secondaryText,
                                      style: const TextStyle(fontSize: 12, color: B.mute),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  Future<void> _selectPrediction(Map<String, dynamic> prediction) async {
    _isSelecting = true;
    _reqId++; // ignore any search still in flight
    if (_isLoading) setState(() => _isLoading = false);
    _removeOverlay();

    final description = prediction['description'] ?? '';
    widget.addressController.text = description;
    widget.addressController.selection = TextSelection.fromPosition(
      TextPosition(offset: description.length),
    );

    // Fetch place details
    final placeId = prediction['place_id'];
    if (placeId != null) {
      await _fetchPlaceDetails(placeId);
    }

    _isSelecting = false;
    _predictions = [];
  }

  Future<void> _fetchPlaceDetails(String placeId) async {
    try {
      final response = await http.get(
        Uri.parse('https://places.googleapis.com/v1/places/$placeId?sessionToken=$_session'),
        headers: {'X-Goog-Api-Key': Config.googleMapsApiKey, 'X-Goog-FieldMask': widget.onLocation == null ? 'addressComponents' : 'addressComponents,location'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        // Map to the legacy address_components shape that _parseAndFillAddress reads
        _parseAndFillAddress({
          'address_components': [
            for (final c in (data['addressComponents'] as List? ?? []))
              {'long_name': c['longText'], 'short_name': c['shortText'], 'types': c['types']},
          ],
        });
        final loc = data['location'];
        if (loc is Map && loc['latitude'] is num && loc['longitude'] is num) {
          widget.onLocation?.call((loc['latitude'] as num).toDouble(), (loc['longitude'] as num).toDouble());
        }
        widget.onAddressSelected?.call();
      }
    } catch (e) {
      debugPrint('Error fetching place details: $e');
    } finally {
      _session = const Uuid().v4(); // the details call ends the session
    }
  }

  void _parseAndFillAddress(Map<String, dynamic> placeDetails) {
    final addressComponents = placeDetails['address_components'] as List<dynamic>? ?? [];

    String? city;
    String? state;
    String? country;
    String? zip;

    for (final component in addressComponents) {
      final types = List<String>.from(component['types'] ?? []);
      final longName = component['long_name'] as String?;
      final shortName = component['short_name'] as String?;

      if (types.contains('locality')) {
        city = longName;
      } else if (types.contains('sublocality_level_1') && city == null) {
        city = longName;
      } else if (types.contains('administrative_area_level_1')) {
        state = longName;
      } else if (types.contains('country')) {
        country = longName;
      } else if (types.contains('postal_code')) {
        zip = shortName ?? longName;
      }
    }

    if (widget.cityController != null && city != null) {
      widget.cityController!.text = city;
    }
    if (widget.stateController != null && state != null) {
      widget.stateController!.text = state;
    }
    if (widget.countryController != null && country != null) {
      widget.countryController!.text = country;
    }
    if (widget.zipController != null && zip != null) {
      widget.zipController!.text = zip;
    }

    debugPrint('📍 Auto-filled address: City=$city, State=$state, Country=$country, ZIP=$zip');
  }

  static OutlineInputBorder _border(Color c, [double w = 1.5]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(B.rField), borderSide: BorderSide(color: c, width: w));

  @override
  Widget build(BuildContext context) {
    final field = CompositedTransformTarget(
      link: _layerLink,
      child: TextFormField(
        scrollPadding: const EdgeInsets.only(bottom: 220), // keep the suggestion list above the keyboard
        controller: widget.addressController,
        focusNode: _focusNode,
        enabled: widget.enabled,
        maxLines: widget.maxLines,
        validator: widget.validator,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: widget.enabled ? B.ink : B.mute),
        cursorColor: B.red,
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          hintStyle: const TextStyle(color: B.faint, fontWeight: FontWeight.w400),
          errorMaxLines: 3,
          errorStyle: const TextStyle(fontSize: 12, color: B.red, fontWeight: FontWeight.w500),
          prefixIcon: const Icon(Icons.location_on_outlined, color: B.mute, size: 20),
          suffixIcon: _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(12.0),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: B.red),
                  ),
                )
              : null,
          border: _border(B.line, 1),
          enabledBorder: _border(B.line, 1),
          disabledBorder: _border(B.fill, 1),
          focusedBorder: _border(B.ink),
          errorBorder: _border(B.red),
          focusedErrorBorder: _border(B.red),
          filled: true,
          fillColor: widget.enabled ? B.surface : B.fill,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
    // Most callers draw their own label above and pass ''; otherwise draw it AmField-style.
    if (widget.label.isEmpty) return field;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Text(widget.label, style: B.label),
      ),
      field,
    ]);
  }
}
