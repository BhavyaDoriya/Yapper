import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_screen.dart'; 
import 'tactical_selector.dart'; 
import 'dusty_atmosphere.dart';
import 'tactical_button.dart';
import 'audio_manager.dart'; // REQUIRED FOR SOUNDS
import 'credits_screen.dart'; // REQUIRED FOR NAVIGATION
import 'llm_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _supabase = Supabase.instance.client;
  
  final _apiKeyController = TextEditingController();
  final _goalController = TextEditingController();
  final _modelController = TextEditingController(); // For manual entry if needed
  
  String _selectedProvider = 'Proxy (Default)';
  String _activeCategory = "Day-to-day Convo";
  String _selectedModel = '';
  
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isFetchingModels = false;

  final List<String> _providers = LLMService.providers;
  List<String> _availableModels = [];

  final List<String> _categories = ["Day-to-day Convo", "Paleontology", "Software Engineering", "Game Design", "Digital Electronics", "Acoustic Music"];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final user = _supabase.auth.currentUser;
    if (user != null) {
      final profile = await _supabase.from('profiles').select().eq('id', user.id).maybeSingle();
      if (profile != null) {
        setState(() {
          _goalController.text = (profile['daily_goal'] ?? 10).toString();
          _activeCategory = profile['active_category'] ?? "Day-to-day Convo";
        });
      }
    }
    
    // Load local LLM settings
    _selectedProvider = await LLMService.getProvider();
    final apiKey = await LLMService.getApiKey();
    _apiKeyController.text = apiKey ?? '';
    _selectedModel = await LLMService.getModel();
    _modelController.text = _selectedModel;
    
    if (_selectedModel.isNotEmpty) {
      _availableModels = [_selectedModel];
    }
    
    setState(() => _isLoading = false);
  }

  Future<void> _fetchModels() async {
    if (_selectedProvider == 'Proxy (Default)' || _apiKeyController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a provider and enter an API key.')));
      return;
    }
    
    setState(() => _isFetchingModels = true);
    
    try {
      final models = await LLMService.fetchModels(_selectedProvider, _apiKeyController.text.trim());
      setState(() {
        _availableModels = models;
        if (models.isNotEmpty && !models.contains(_selectedModel)) {
          _selectedModel = models.first;
          _modelController.text = _selectedModel;
        }
      });
      if (models.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No models found. You can enter it manually.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Models fetched successfully.')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(() => _isFetchingModels = false);
    }
  }

  Future<void> _saveSettings() async {
    AudioManager().playThump(); // TRIGGER GEAR SOUND
    setState(() => _isSaving = true);
    try {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        int newGoal = int.tryParse(_goalController.text.trim()) ?? 10;
        await _supabase.from('profiles').update({
          'daily_goal': newGoal,
          'active_category': _activeCategory,
        }).eq('id', user.id);
        
        await LLMService.setProvider(_selectedProvider);
        await LLMService.setApiKey(_apiKeyController.text);
        
        // If models are fetched, save selected one. Else fallback to manual entry
        final selectedModel = _availableModels.isNotEmpty ? _selectedModel : _modelController.text.trim();
        await LLMService.setModel(selectedModel);
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CONFIGURATION SECURED')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        bool isTypingMatch = false;
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: const Color(0xFF111114),
              shape: Border.all(color: Colors.redAccent.withOpacity(0.5), width: 1),
              title: const Text('DELETE ACCOUNT?', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, letterSpacing: 2.0)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('This will permanently erase your memory bank, settings, and authentication record. This cannot be undone.', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
                  const SizedBox(height: 20),
                  TextField(
                    onChanged: (val) {
                      setStateDialog(() => isTypingMatch = val.trim() == 'DELETE');
                    },
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurface, letterSpacing: 2.0),
                    decoration: InputDecoration(
                      hintText: 'Type DELETE to confirm',
                      hintStyle: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4)),
                      enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.redAccent)),
                      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.redAccent, width: 2)),
                    ),
                  )
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text('CANCEL', style: TextStyle(color: Theme.of(context).colorScheme.primary, letterSpacing: 1.5)),
                ),
                TextButton(
                  onPressed: isTypingMatch ? () => Navigator.pop(context, true) : null,
                  child: Text('ERASE', style: TextStyle(color: isTypingMatch ? Colors.redAccent : Colors.redAccent.withOpacity(0.3), fontWeight: FontWeight.bold, letterSpacing: 2.0)),
                ),
              ],
            );
          }
        );
      },
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);
    try {
      await _supabase.rpc('delete_user');
      await _supabase.auth.signOut();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const AuthScreen()),
          (route) => false, 
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent));
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) return Scaffold(backgroundColor: Colors.black, body: Center(child: CircularProgressIndicator(color: theme.colorScheme.primary)));

    return Stack(
      children: [
        const DustyAtmosphere(), 

        Scaffold(
          backgroundColor: Colors.transparent, 
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: const Text('SYSTEM CONFIG'),
          ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 600, 
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("APP PREFERENCES", style: TextStyle(color: theme.colorScheme.primary.withOpacity(0.4), fontWeight: FontWeight.bold, letterSpacing: 3.0, fontSize: 11)),
                      const SizedBox(height: 20),
                      
                      TacticalSelector(
                        label: 'PRIMARY FOCUS',
                        options: _categories,
                        currentValue: _activeCategory,
                        onChanged: (val) => setState(() => _activeCategory = val),
                      ),
                      const SizedBox(height: 8),

                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("DAILY WORD GOAL", style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.bold, letterSpacing: 2.0, fontSize: 13)),
                            SizedBox(
                              width: 160, 
                              child: TextField(
                                controller: _goalController,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2, fontSize: 18),
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                  enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24, width: 1)),
                                  focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: theme.colorScheme.primary, width: 2)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 60),

                      Text("AI ENGINE CONFIGURATION", style: TextStyle(color: theme.colorScheme.primary.withOpacity(0.4), fontWeight: FontWeight.bold, letterSpacing: 3.0, fontSize: 11)),
                      const SizedBox(height: 20),

                      TacticalSelector(
                        label: 'AI PROVIDER',
                        options: _providers,
                        currentValue: _selectedProvider,
                        onChanged: (val) => setState(() => _selectedProvider = val),
                      ),
                      const SizedBox(height: 8),

                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("CUSTOM API KEY", style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.bold, letterSpacing: 2.0, fontSize: 13)),
                            SizedBox(
                              width: 160, 
                              child: TextField(
                                controller: _apiKeyController,
                                obscureText: true,
                                textAlign: TextAlign.center,
                                style: const TextStyle(letterSpacing: 2, fontSize: 18),
                                decoration: InputDecoration(
                                  hintText: 'sk-...',
                                  hintStyle: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.2)),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                  enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24, width: 1)),
                                  focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: theme.colorScheme.primary, width: 2)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      
                      const SizedBox(height: 20),
                      
                      if (_selectedProvider != 'Proxy (Default)') ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("MODEL", style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.bold, letterSpacing: 2.0, fontSize: 13)),
                            ElevatedButton(
                              onPressed: _isFetchingModels ? null : _fetchModels,
                              style: ElevatedButton.styleFrom(backgroundColor: theme.colorScheme.primary.withOpacity(0.2)),
                              child: _isFetchingModels 
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : Text("FETCH MODELS", style: TextStyle(color: theme.colorScheme.primary, fontSize: 10, letterSpacing: 1.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_availableModels.isNotEmpty)
                          TacticalSelector(
                            label: '', // Hidden label as it's inline
                            options: _availableModels,
                            currentValue: _availableModels.contains(_selectedModel) ? _selectedModel : _availableModels.first,
                            onChanged: (val) => setState(() {
                              _selectedModel = val;
                              _modelController.text = val;
                            }),
                          )
                        else
                          TextField(
                            controller: _modelController,
                            textAlign: TextAlign.center,
                            style: const TextStyle(letterSpacing: 1.5, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: 'e.g. gpt-4',
                              hintStyle: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.2)),
                              enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: theme.colorScheme.primary)),
                            ),
                            onChanged: (val) => _selectedModel = val,
                          ),
                      ],
                      
                      const SizedBox(height: 60),

                      TacticalButton(
                        label: "INITIALIZE CHANGES",
                        onTap: _isSaving ? null : _saveSettings,
                        isLoading: _isSaving,
                      ),

                      const SizedBox(height: 60),

                      Text("SYSTEM DATA", style: TextStyle(color: theme.colorScheme.primary.withOpacity(0.4), fontWeight: FontWeight.bold, letterSpacing: 3.0, fontSize: 11)),
                      const SizedBox(height: 20),

                      InkWell(
                        onTap: () {
                          AudioManager().playClick();
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const CreditsScreen()));
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          width: double.infinity,
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: theme.colorScheme.primary.withOpacity(0.3), width: 1)),
                          ),
                          child: Text("VIEW ENGINE CREDITS", style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.8), letterSpacing: 2.0, fontWeight: FontWeight.bold)),
                        ),
                      ),

                      const SizedBox(height: 60),

                      Text("DANGER ZONE", style: TextStyle(color: Colors.redAccent.withOpacity(0.6), fontWeight: FontWeight.bold, letterSpacing: 3.0, fontSize: 11)),
                      const SizedBox(height: 20),
                      
                      TacticalButton(
                        label: "DELETE ACCOUNT",
                        onTap: _isLoading ? null : _deleteAccount,
                        isDanger: true,
                        isLoading: _isLoading,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}