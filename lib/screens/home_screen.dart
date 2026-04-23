import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/sharepoint_service.dart';
import 'file_browser_screen.dart';
import 'file_viewer_screen.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  final AuthService authService;

  const HomeScreen({super.key, required this.authService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late SharePointService _spService;
  List<SharePointSite> _sites = [];
  bool _isLoadingSites = true;
  String? _sitesError;
  final TextEditingController _searchController = TextEditingController();
  bool _isSearchResult = false;

  @override
  void initState() {
    super.initState();
    _spService = SharePointService(
      getAccessToken: () => widget.authService.accessToken ?? '',
    );
    _loadFollowedSites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFollowedSites() async {
    setState(() {
      _isLoadingSites = true;
      _sitesError = null;
      _isSearchResult = false;
    });

    try {
      await widget.authService.getValidAccessToken();
      final sites = await _spService.listSites();
      if (!mounted) return;
      setState(() {
        _sites = sites;
        _isLoadingSites = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sitesError = e.toString();
        _isLoadingSites = false;
      });
    }
  }

  Future<void> _searchSites(String query) async {
    if (query.trim().isEmpty) {
      _loadFollowedSites();
      return;
    }

    setState(() {
      _isLoadingSites = true;
      _sitesError = null;
      _isSearchResult = true;
    });

    try {
      await widget.authService.getValidAccessToken();
      final sites = await _spService.searchSites(query.trim());
      if (!mounted) return;
      setState(() {
        _sites = sites;
        _isLoadingSites = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sitesError = e.toString();
        _isLoadingSites = false;
      });
    }
  }

  Future<void> _signOut() async {
    await widget.authService.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(authService: widget.authService),
      ),
      (route) => false,
    );
  }

  void _openOneDrive() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileBrowserScreen(
          authService: widget.authService,
          folderName: 'OneDrive',
        ),
      ),
    );
  }

  void _openSite(SharePointSite site) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _SiteDrivesScreen(
          authService: widget.authService,
          spService: _spService,
          site: site,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SharePoint Viewer'),
        backgroundColor: const Color(0xFF0078D4),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
            tooltip: 'Sign Out',
          ),
        ],
      ),
      body: ListView(
        children: [
          // OneDrive section
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'OneDrive for Business',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.cloud, color: Color(0xFF0078D4), size: 36),
            title: const Text('My Files'),
            subtitle: const Text('OneDrive for Business'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openOneDrive,
          ),
          const Divider(),

          // SharePoint Sites section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Text(
                  _isSearchResult ? 'Search Results' : 'SharePoint Sites',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
                const Spacer(),
                if (_isLoadingSites)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search SharePoint sites...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          _loadFollowedSites();
                        },
                      )
                    : null,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: _searchSites,
              onChanged: (v) => setState(() {}),
            ),
          ),
          const SizedBox(height: 8),
          if (_sitesError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  Text(
                    _sitesError!,
                    style: const TextStyle(color: Colors.red, fontSize: 13),
                  ),
                  TextButton(
                    onPressed: _loadFollowedSites,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          if (!_isLoadingSites && _sitesError == null && _sites.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _isSearchResult
                    ? 'No sites found for that search.'
                    : 'No followed sites.\nSearch above to find SharePoint sites.',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          ..._sites.map(
            (site) => ListTile(
              leading: const Icon(Icons.language,
                  color: Color(0xFF0078D4), size: 36),
              title: Text(
                site.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                site.description ?? site.webUrl ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSite(site),
            ),
          ),
        ],
      ),
    );
  }
}

// Screen that lists document libraries (drives) for a SharePoint site
class _SiteDrivesScreen extends StatefulWidget {
  final AuthService authService;
  final SharePointService spService;
  final SharePointSite site;

  const _SiteDrivesScreen({
    required this.authService,
    required this.spService,
    required this.site,
  });

  @override
  State<_SiteDrivesScreen> createState() => _SiteDrivesScreenState();
}

class _SiteDrivesScreenState extends State<_SiteDrivesScreen> {
  List<SharePointDrive> _drives = [];
  bool _isLoading = true;
  String? _error;
  List<SharePointPage> _pages = [];
  bool _isPagesLoading = true;
  String? _pagesError;

  @override
  void initState() {
    super.initState();
    _loadDrives();
    _loadPages();
  }

  Future<void> _loadDrives() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await widget.authService.getValidAccessToken();
      final drives = await widget.spService.listSiteDrives(widget.site.id);
      if (!mounted) return;
      setState(() {
        _drives = drives;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _openDrive(SharePointDrive drive) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileBrowserScreen(
          authService: widget.authService,
          driveId: drive.id,
          folderName: drive.name,
        ),
      ),
    );
  }

  Future<void> _loadPages() async {
    setState(() {
      _isPagesLoading = true;
      _pagesError = null;
    });

    try {
      await widget.authService.getValidAccessToken();
      final pages = await widget.spService.listSitePages(widget.site.id);
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _isPagesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pagesError = e.toString();
        _isPagesLoading = false;
      });
    }
  }

  void _openPage(SharePointPage page) {
    if (page.webUrl == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileViewerScreen(
          url: page.webUrl!,
          fileName: page.title,
          authService: widget.authService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.site.displayName),
        backgroundColor: const Color(0xFF0078D4),
        foregroundColor: Colors.white,
      ),
      body: _buildBody(),
      bottomNavigationBar: BottomAppBar(
        color: const Color(0xFF0078D4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.home, color: Colors.white),
              label: const Text('Home', style: TextStyle(color: Colors.white)),
              onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _isPagesLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_loadDrives(), _loadPages()]);
      },
      child: ListView(
        children: [
          // Document Libraries section
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Document Libraries',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
          ),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            )
          else if (_drives.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No document libraries found',
                  style: TextStyle(color: Colors.grey)),
            )
          else
            ..._drives.map(
              (drive) => ListTile(
                leading: const Icon(Icons.folder_special,
                    color: Color(0xFF0078D4), size: 36),
                title: Text(drive.name),
                subtitle: Text(
                  drive.description ?? drive.driveType ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openDrive(drive),
              ),
            ),
          const Divider(),

          // Site Pages section
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Site Pages',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
          ),
          if (_isPagesLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_pagesError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_pagesError!,
                  style: const TextStyle(color: Colors.red)),
            )
          else if (_pages.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No pages found',
                  style: TextStyle(color: Colors.grey)),
            )
          else
            ..._pages.map(
              (page) => ListTile(
                leading: const Icon(Icons.article,
                    color: Color(0xFF0078D4), size: 36),
                title: Text(
                  page.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  page.description ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openPage(page),
              ),
            ),
        ],
      ),
    );
  }
}
