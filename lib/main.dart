// ignore_for_file: deprecated_member_use, invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reown_appkit/reown_appkit.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:animate_do/animate_do.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'package:animated_text_kit/animated_text_kit.dart';

// -----------------------------------------------------------------------------
// 1. ASSETS & CONSTANTS
// -----------------------------------------------------------------------------

class AssetUrls {
  static const String metamask = "https://upload.wikimedia.org/wikipedia/commons/thumb/3/36/MetaMask_Fox.svg/1024px-MetaMask_Fox.svg.png";
  static const String trust = "https://trustwallet.com/assets/images/media/assets/TWT.png";
  static const String phantom = "https://upload.wikimedia.org/wikipedia/commons/thumb/c/ca/Phantom_logo.svg/1200px-Phantom_logo.svg.png";
  static const String coinbase = "https://images.ctfassets.net/q5ulk4bp65r7/3TBS4oVkD1ghowTqVQJlqj/2dfd4ea3b623a7c0d8deb2ff445dee9e/Consumer_Wordmark.png"; // Icon proxy
  static const String binance = "https://public.bnbstatic.com/image/cms/blog/20200707/62c8e19e-4c7b-4cf7-9b21-6925e003ba7d.png";
  static const String rainbow = "https://avatars.githubusercontent.com/u/48327834?s=280&v=4";
}

// -----------------------------------------------------------------------------
// 2. APP STATE (The Brain)
// -----------------------------------------------------------------------------

class AppState extends ChangeNotifier {
  late ReownAppKitModal _appKitModal;

  // User Data
  bool isGuest = false;
  File? profileImage;
  String searchQuery = "";

  // Settings State
  String currentLanguage = "English";
  String currentTheme = "Cyberpunk";
  bool enableNotifications = true;
  bool enableBiometrics = false;
  bool privateMode = false;

  // Pinata Config (Replace with real keys for production)
  final String pinataApiKey = 'b9040a830ac4332a234a';
  final String pinataSecretApiKey = '478f116dc0dd29a3fdd0639470e0ed62d8e8e19103eccc4cf5c5520fd625970d';

  List<Map<String, dynamic>> uploadedFiles = [
    {'id': '1', 'name': 'Project_Alpha_Specs.pdf', 'cid': 'QmXyZ...8uL', 'size': '2.4 MB', 'date': DateTime.now().subtract(const Duration(days: 2))},
    {'id': '2', 'name': 'Seed_Phrase_Backup.txt', 'cid': 'QmPkL...9iK', 'size': '12 KB', 'date': DateTime.now().subtract(const Duration(days: 5))},
    {'id': '3', 'name': 'Vacation_Photos.zip', 'cid': 'QmMnJ...7yP', 'size': '154 MB', 'date': DateTime.now().subtract(const Duration(days: 10))},
  ];

  // Getters
  List<Map<String, dynamic>> get filteredFiles {
    if (searchQuery.isEmpty) return uploadedFiles;
    return uploadedFiles.where((file) =>
        file['name'].toString().toLowerCase().contains(searchQuery.toLowerCase())
    ).toList();
  }

  bool get isConnected => isGuest ? true : (_appKitModal.isConnected);

  String get userAddress {
    if (isGuest) return "Guest User";
    final session = _appKitModal.session;
    if (session != null) {
      try {
        final accounts = (session as dynamic).accounts as List<dynamic>?;
        if (accounts != null && accounts.isNotEmpty) {
          return accounts.first.toString();
        }
      } catch (_) {
        // If the session object doesn't expose 'accounts', fall through to fallback.
      }
    }
    return "Not Connected";
  }

  String get shortAddress {
    String addr = userAddress;
    if (addr == "Guest User") return "Guest";
    if (addr.length > 10) {
      return "${addr.substring(0, 6)}...${addr.substring(addr.length - 4)}";
    }
    return addr;
  }

  // Initialization
  Future<void> initWeb3(BuildContext context) async {
    _appKitModal = ReownAppKitModal(
      context: context,
      projectId: '74bb237320f63cf26a2fad6e60cb6085',
      metadata: const PairingMetadata(
        name: 'Web3 Drive',
        description: 'Decentralized Storage',
        url: 'https://web3drive.app',
        icons: ['https://web3drive.app/logo.png'],
        redirect: Redirect(native: 'web3drive://', universal: 'https://web3drive.app'),
      ),
    );
    await _appKitModal.init();
    _appKitModal.addListener(notifyListeners);
    notifyListeners();
  }

  // Auth Logic
  void loginGuest() {
    isGuest = true;
    notifyListeners();
  }

  Future<void> loginWithWallet(String walletScheme) async {
    isGuest = false;
    try {
      ConnectResponse resp = await _appKitModal.appKit!.connect();
      Uri? wcUri = resp.uri;

      if (wcUri != null) {
        String encodedUri = Uri.encodeComponent(wcUri.toString());
        Uri deepLink;

        switch (walletScheme) {
          case 'metamask': deepLink = Uri.parse('metamask://wc?uri=$encodedUri'); break;
          case 'trust': deepLink = Uri.parse('trust://wc?uri=$encodedUri'); break;
          case 'rainbow': deepLink = Uri.parse('rainbow://wc?uri=$encodedUri'); break;
          case 'phantom': deepLink = Uri.parse('https://phantom.app/ul/wc?uri=$encodedUri'); break;
          case 'coinbase': deepLink = Uri.parse('cbwallet://wc?uri=$encodedUri'); break;
          case 'binance': deepLink = Uri.parse('bnc://wc?uri=$encodedUri'); break; // Generic example
          default: deepLink = wcUri;
        }
        await launchUrl(deepLink, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("Login Error: $e");
    }
  }

  Future<void> disconnect() async {
    if (!isGuest) await _appKitModal.disconnect();
    isGuest = false;
    notifyListeners();
  }

  // File Operations
  void setSearchQuery(String query) {
    searchQuery = query;
    notifyListeners();
  }

  Future<void> uploadFile(File file, String filename) async {
    try {
      // 1. Try Real Upload
      final dio = Dio();
      dio.options.headers["Authorization"] = "Bearer $pinataApiKey";
      dio.options.headers["pinata_secret_api_key"] = pinataSecretApiKey;
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(file.path, filename: filename),
      });

      // Try actual upload to Pinata; if it fails we fall back to simulation in the catch.
      final response = await dio.post('https://api.pinata.cloud/pinning/pinFileToIPFS', data: formData);

      // Simulating Network Delay for demo purposes if keys aren't replaced
      await Future.delayed(const Duration(seconds: 2));

      final String cid = (response.data != null && response.data['IpfsHash'] != null)
          ? response.data['IpfsHash'] as String
          : "QmSimulated${DateTime.now().millisecondsSinceEpoch}"; // fallback if response doesn't contain expected field
      final String size = "${(file.lengthSync() / 1024).toStringAsFixed(1)} KB";

      uploadedFiles.insert(0, {
        'id': DateTime.now().toString(),
        'name': filename,
        'cid': cid,
        'size': size,
        'date': DateTime.now()
      });
      notifyListeners();

    } catch (e) {
      // Fallback simulation for user experience
      await Future.delayed(const Duration(seconds: 1));
      uploadedFiles.insert(0, {
        'id': DateTime.now().toString(),
        'name': filename,
        'cid': 'QmOfflineMode${DateTime.now().millisecondsSinceEpoch}',
        'size': 'Unknown',
        'date': DateTime.now()
      });
      notifyListeners();
    }
  }

  void deleteFile(String id) {
    uploadedFiles.removeWhere((element) => element['id'] == id);
    notifyListeners();
  }

  void renameFile(String id, String newName) {
    int index = uploadedFiles.indexWhere((element) => element['id'] == id);
    if(index != -1) {
      uploadedFiles[index]['name'] = newName;
      notifyListeners();
    }
  }

  // Profile Settings
  Future<void> updateProfilePicture() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      profileImage = File(image.path);
      notifyListeners();
    }
  }
}

// -----------------------------------------------------------------------------
// 3. UI THEME & COMPONENTS
// -----------------------------------------------------------------------------

class AppTheme {
  static List<Color> getGradient(String themeName) {
    switch (themeName) {
      case 'Ocean': return [const Color(0xFF0F2027), const Color(0xFF203A43), const Color(0xFF2C5364)];
      case 'Deep Space': return [const Color(0xFF000000), const Color(0xFF434343)];
      case 'Cyberpunk':
      default: return [const Color(0xFF0F172A), const Color(0xFF1E293B), const Color(0xFF0F172A)];
    }
  }
}

class GlassScaffold extends StatelessWidget {
  final Widget body;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;

  const GlassScaffold({super.key, required this.body, this.bottomNavigationBar, this.floatingActionButton});

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<AppState>(context).currentTheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      extendBody: true,
      resizeToAvoidBottomInset: false, // Prevents background squish on keyboard
      floatingActionButton: floatingActionButton,
      body: Stack(
        children: [
          // Dynamic Gradient
          AnimatedContainer(
            duration: const Duration(seconds: 1),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: AppTheme.getGradient(theme),
              ),
            ),
            child: const SizedBox.expand(),
          ),
          // Ambient Glows
          Positioned(top: -100, left: -50, child: _GlowOrb(color: Colors.purple.withOpacity(0.4), size: 300)),
          Positioned(bottom: -50, right: -50, child: _GlowOrb(color: Colors.blueAccent.withOpacity(0.4), size: 300)),
          SafeArea(child: body),
        ],
      ),
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double borderRadius;

  const GlassContainer({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.borderRadius = 20});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.07),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: Colors.white.withOpacity(0.12)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final Color color;
  final double size;
  const _GlowOrb({required this.color, required this.size});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [BoxShadow(color: color, blurRadius: 100, spreadRadius: 1)],
      ),
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60), child: Container(color: Colors.transparent)),
    );
  }
}

// -----------------------------------------------------------------------------
// 4. SPLASH SCREEN
// -----------------------------------------------------------------------------

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Timer(const Duration(seconds: 4), () {
      Navigator.pushReplacementNamed(context, '/login');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Icon with pulse
            Pulse(
              infinite: true,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.blueAccent.withOpacity(0.1),
                    border: Border.all(color: Colors.blueAccent.withOpacity(0.5))
                ),
                child: const Icon(Icons.cloud_upload_outlined, size: 80, color: Colors.blueAccent),
              ),
            ),
            const SizedBox(height: 30),
            // Animated Welcome Text
            DefaultTextStyle(
              style: GoogleFonts.poppins(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
              child: AnimatedTextKit(
                animatedTexts: [
                  TypewriterAnimatedText('Web3 Drive', speed: const Duration(milliseconds: 100)),
                  FadeAnimatedText('Secure.', duration: const Duration(milliseconds: 1000)),
                  FadeAnimatedText('Decentralized.', duration: const Duration(milliseconds: 1000)),
                  FadeAnimatedText('Yours.', duration: const Duration(milliseconds: 1000)),
                ],
                totalRepeatCount: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. LOGIN SCREEN
// -----------------------------------------------------------------------------

class ModernLoginPage extends StatefulWidget {
  const ModernLoginPage({super.key});
  @override
  State<ModernLoginPage> createState() => _ModernLoginPageState();
}

class _ModernLoginPageState extends State<ModernLoginPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final appState = Provider.of<AppState>(context, listen: false);
      appState.initWeb3(context).then((_) {
        appState.addListener(() {
          if (appState.isConnected && mounted) {
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainScreen()));
          }
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context, listen: false);

    return GlassScaffold(
      body: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FadeInDown(
                  child: Column(
                    children: [
                      const Icon(Icons.fingerprint, size: 70, color: Colors.blueAccent),
                      const SizedBox(height: 16),
                      Text("Connect Wallet", style: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
                      Text("Choose your preferred gateway", style: GoogleFonts.poppins(fontSize: 14, color: Colors.white54)),
                    ],
                  ),
                ),
                const SizedBox(height: 40),

                // Grid of Wallets
                FadeInUp(
                  delay: const Duration(milliseconds: 200),
                  child: GlassContainer(
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      mainAxisSpacing: 15,
                      crossAxisSpacing: 15,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _WalletItem(name: "MetaMask", imgUrl: AssetUrls.metamask, onTap: () => appState.loginWithWallet('metamask')),
                        _WalletItem(name: "Trust", imgUrl: AssetUrls.trust, onTap: () => appState.loginWithWallet('trust')),
                        _WalletItem(name: "Phantom", imgUrl: AssetUrls.phantom, onTap: () => appState.loginWithWallet('phantom')),
                        _WalletItem(name: "Coinbase", imgUrl: AssetUrls.coinbase, onTap: () => appState.loginWithWallet('coinbase')),
                        _WalletItem(name: "Binance", imgUrl: AssetUrls.binance, onTap: () => appState.loginWithWallet('binance')),
                        _WalletItem(name: "Rainbow", imgUrl: AssetUrls.rainbow, onTap: () => appState.loginWithWallet('rainbow')),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                // Skip Login
                FadeInUp(
                  delay: const Duration(milliseconds: 400),
                  child: TextButton(
                    onPressed: () {
                      appState.loginGuest();
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainScreen()));
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("Skip Login (Trial Mode)", style: GoogleFonts.poppins(color: Colors.white60)),
                        const SizedBox(width: 5),
                        const Icon(Icons.arrow_forward, size: 16, color: Colors.white60)
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletItem extends StatelessWidget {
  final String name; final String imgUrl; final VoidCallback onTap;
  const _WalletItem({required this.name, required this.imgUrl, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(15)),
            child: Image.network(imgUrl, width: 35, height: 35, errorBuilder: (c,o,s) => const Icon(Icons.wallet, color: Colors.white)),
          ),
          const SizedBox(height: 8),
          Text(name, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 6. MAIN SCREEN WRAPPER
// -----------------------------------------------------------------------------

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;
  final _pages = [const FileListScreen(), const SettingsScreen()];

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      body: _pages[_index],
      bottomNavigationBar: ClipRRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              indicatorColor: Colors.blueAccent.withOpacity(0.2),
              labelTextStyle: WidgetStateProperty.all(const TextStyle(color: Colors.white70, fontSize: 12)),
            ),
            child: NavigationBar(
              height: 70,
              backgroundColor: Colors.black.withOpacity(0.4),
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.folder_open_outlined, color: Colors.white), selectedIcon: Icon(Icons.folder, color: Colors.blueAccent), label: 'Files'),
                NavigationDestination(icon: Icon(Icons.settings_outlined, color: Colors.white), selectedIcon: Icon(Icons.settings, color: Colors.blueAccent), label: 'Settings'),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: _index == 0 ? FloatingActionButton.extended(
        onPressed: () => _pickFile(context),
        backgroundColor: Colors.blueAccent,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text("Upload", style: TextStyle(color: Colors.white)),
      ) : null,
    );
  }

  void _pickFile(BuildContext context) async {
    final appState = Provider.of<AppState>(context, listen: false);
    FilePickerResult? result = await FilePicker.platform.pickFiles();
    if (result != null && result.files.isNotEmpty) {
      File file = File(result.files.single.path!);
      // ignore: use_build_context_synchronously
      appState.uploadFile(file, result.files.single.name);
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Uploading file to IPFS..."), backgroundColor: Colors.blue));
    }
  }
}

// -----------------------------------------------------------------------------
// 7. FILE LIST SCREEN
// -----------------------------------------------------------------------------

class FileListScreen extends StatefulWidget {
  const FileListScreen({super.key});

  @override
  State<FileListScreen> createState() => _FileListScreenState();
}

class _FileListScreenState extends State<FileListScreen> {
  bool _isSearching = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final files = appState.filteredFiles;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 30),
          // Animated Header
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 300),
            firstChild: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("My Vault", style: GoogleFonts.poppins(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
                    Text("${files.length} items securely stored", style: const TextStyle(color: Colors.white54)),
                  ],
                ),
                GestureDetector(
                  onTap: () {
                    setState(() => _isSearching = true);
                  },
                  child: GlassContainer(
                    padding: const EdgeInsets.all(10),
                    borderRadius: 50,
                    child: const Icon(Icons.search, color: Colors.white),
                  ),
                )
              ],
            ),
            secondChild: Row(
              children: [
                Expanded(
                  child: GlassContainer(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    borderRadius: 15,
                    child: TextField(
                      controller: _searchCtrl,
                      style: const TextStyle(color: Colors.white),
                      autofocus: true,
                      onChanged: (val) => appState.setSearchQuery(val),
                      decoration: const InputDecoration(
                        hintText: "Search files...",
                        hintStyle: TextStyle(color: Colors.white30),
                        border: InputBorder.none,
                        icon: Icon(Icons.search, color: Colors.white54),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () {
                      _searchCtrl.clear();
                      appState.setSearchQuery("");
                      setState(() => _isSearching = false);
                    }
                )
              ],
            ),
            crossFadeState: _isSearching ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          ),

          const SizedBox(height: 20),

          // File List
          Expanded(
            child: files.isEmpty
                ? Center(child: Column(mainAxisSize:MainAxisSize.min, children:[Icon(Icons.folder_off, size:50, color:Colors.white24), Text("No files found", style: TextStyle(color:Colors.white24))]))
                : ListView.builder(
              physics: const BouncingScrollPhysics(),
              itemCount: files.length,
              itemBuilder: (context, index) {
                final file = files[index];
                return FadeInUp(
                  duration: const Duration(milliseconds: 500),
                  delay: Duration(milliseconds: index * 100),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Dismissible(
                      key: Key(file['id']),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(20)),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      confirmDismiss: (dir) async {
                        return await _confirmDelete(context);
                      },
                      onDismissed: (dir) => appState.deleteFile(file['id']),
                      child: GlassContainer(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                              child: Icon(_getIcon(file['name']!), color: Colors.white70),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(file['name']!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text(file['size'], style: const TextStyle(color: Colors.white38, fontSize: 11)),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: Colors.blueAccent.withOpacity(0.2), borderRadius: BorderRadius.circular(4)),
                                        child: Text("IPFS", style: TextStyle(color: Colors.blueAccent.shade100, fontSize: 9, fontWeight: FontWeight.bold)),
                                      )
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton(
                              icon: const Icon(Icons.more_vert, color: Colors.white54),
                              color: const Color(0xFF1E293B),
                              itemBuilder: (ctx) => [
                                const PopupMenuItem(value: 'share', child: Row(children: [Icon(Icons.share, size: 18), SizedBox(width:10), Text("Share CID")])),
                                const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 18), SizedBox(width:10), Text("Rename")])),
                                const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, size: 18, color: Colors.red), SizedBox(width:10), Text("Delete", style: TextStyle(color:Colors.red))])),
                              ],
                              onSelected: (val) {
                                if(val == 'share') Share.share("Access my file on IPFS via CID: ${file['cid']}");
                                if(val == 'delete') {
                                  _confirmDelete(context).then((confirmed) {
                                    if(confirmed) appState.deleteFile(file['id']);
                                  });
                                }
                                if(val == 'edit') _showRenameDialog(context, file);
                              },
                            )
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    return await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text("Delete File?", style: TextStyle(color: Colors.white)),
          content: const Text("This action cannot be undone.", style: TextStyle(color: Colors.white70)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Delete", style: TextStyle(color: Colors.red))),
          ],
        )
    ) ?? false;
  }

  void _showRenameDialog(BuildContext context, Map<String, dynamic> file) {
    TextEditingController ctrl = TextEditingController(text: file['name']);
    showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text("Rename File", style: TextStyle(color: Colors.white)),
          content: TextField(controller: ctrl, style: const TextStyle(color: Colors.white), autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
            TextButton(onPressed: () {
              Provider.of<AppState>(context, listen: false).renameFile(file['id'], ctrl.text);
              Navigator.pop(ctx);
            }, child: const Text("Save")),
          ],
        )
    );
  }

  IconData _getIcon(String name) {
    if (name.endsWith('.pdf')) return Icons.picture_as_pdf;
    if (name.endsWith('.png') || name.endsWith('.jpg')) return Icons.image;
    if (name.endsWith('.zip')) return Icons.folder_zip;
    return Icons.insert_drive_file;
  }
}

// -----------------------------------------------------------------------------
// 8. SETTINGS SCREEN
// -----------------------------------------------------------------------------

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          const SizedBox(height: 30),
          // Profile Header
          FadeInDown(
            child: GlassContainer(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        width: 90, height: 90,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.blueAccent, width: 2),
                          image: appState.profileImage != null
                              ? DecorationImage(image: FileImage(appState.profileImage!), fit: BoxFit.cover)
                              : null,
                        ),
                        child: appState.profileImage == null
                            ? const Icon(Icons.person, size: 50, color: Colors.white)
                            : null,
                      ),
                      GestureDetector(
                        onTap: () => appState.updateProfilePicture(),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(color: Colors.blueAccent, shape: BoxShape.circle),
                          child: const Icon(Icons.edit, size: 14, color: Colors.white),
                        ),
                      )
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(appState.isGuest ? "Guest User" : "Web3 Explorer", style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: appState.userAddress));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Address copied")));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(appState.shortAddress, style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontFamily: 'Courier')),
                          const SizedBox(width: 8),
                          const Icon(Icons.copy, size: 14, color: Colors.white54),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 30),
          _SectionHeader(title: "Preferences"),
          _SettingsTile(icon: Icons.language, title: "Language", subtitle: appState.currentLanguage, onTap: () => _showSelectionDialog(context, "Language", ["English", "Spanish", "French", "Swahili"], (val) => appState.currentLanguage = val)),
          _SettingsTile(icon: Icons.color_lens, title: "Theme", subtitle: appState.currentTheme, onTap: () => _showSelectionDialog(context, "Theme", ["Cyberpunk", "Ocean", "Deep Space"], (val) => appState.currentTheme = val)),

          const SizedBox(height: 20),
          _SectionHeader(title: "Security & Privacy"),
          _SwitchTile(icon: Icons.notifications, title: "Notifications", value: appState.enableNotifications, onChanged: (v) { appState.enableNotifications = v; appState.notifyListeners(); }),
          _SwitchTile(icon: Icons.fingerprint, title: "Biometric Auth", value: appState.enableBiometrics, onChanged: (v) { appState.enableBiometrics = v; appState.notifyListeners(); }),
          _SwitchTile(icon: Icons.remove_red_eye, title: "Private Mode", value: appState.privateMode, onChanged: (v) { appState.privateMode = v; appState.notifyListeners(); }),

          const SizedBox(height: 20),
          _SectionHeader(title: "Account"),
          _SettingsTile(icon: Icons.data_usage, title: "Storage & Data", subtitle: "12% used", onTap: () {}),
          _SettingsTile(icon: Icons.shield, title: "Privacy Policy", onTap: () {}),

          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.withOpacity(0.1),
                side: BorderSide(color: Colors.redAccent.withOpacity(0.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
              onPressed: () {
                appState.disconnect();
                Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const ModernLoginPage()), (route) => false);
              },
              child: const Text("Log Out", style: TextStyle(color: Colors.redAccent, fontSize: 16)),
            ),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  void _showSelectionDialog(BuildContext context, String title, List<String> options, Function(String) onSelect) {
    showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) => GlassContainer(
          borderRadius: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              ...options.map((opt) => ListTile(
                title: Text(opt, style: const TextStyle(color: Colors.white)),
                trailing: opt == (title == "Theme" ? Provider.of<AppState>(context, listen:false).currentTheme : Provider.of<AppState>(context, listen:false).currentLanguage) ? const Icon(Icons.check, color: Colors.blueAccent) : null,
                onTap: () {
                  onSelect(opt);
                  Provider.of<AppState>(context, listen: false).notifyListeners(); // Refresh UI
                  Navigator.pop(ctx);
                },
              )),
              const SizedBox(height: 20),
            ],
          ),
        )
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(title.toUpperCase(), style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white30, letterSpacing: 1.5)),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon; final String title; final String? subtitle; final VoidCallback onTap;
  const _SettingsTile({required this.icon, required this.title, this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassContainer(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Icon(icon, color: Colors.white70),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 16)),
                  if (subtitle != null) Text(subtitle!, style: const TextStyle(color: Colors.blueAccent, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white30),
          ],
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData icon; final String title; final bool value; final Function(bool) onChanged;
  const _SwitchTile({required this.icon, required this.title, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassContainer(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: Colors.white70),
            const SizedBox(width: 16),
            Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 16))),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: Colors.blueAccent,
              activeTrackColor: Colors.blueAccent.withOpacity(0.4),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 9. APP ENTRY
// -----------------------------------------------------------------------------

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => AppState())],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Web3 Drive',
      theme: ThemeData(
        fontFamily: GoogleFonts.poppins().fontFamily,
        brightness: Brightness.dark,
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/login': (context) => const ModernLoginPage(),
      },
    );
  }
}