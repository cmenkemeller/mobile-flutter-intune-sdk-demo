import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/sharepoint_service.dart';
import 'file_viewer_screen.dart';

class FileBrowserScreen extends StatefulWidget {
  final AuthService authService;
  final String? folderId;
  final String? folderName;
  final String? driveId;

  const FileBrowserScreen({
    super.key,
    required this.authService,
    this.folderId,
    this.folderName,
    this.driveId,
  });

  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen> {
  late SharePointService _spService;
  List<SharePointItem> _items = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _spService = SharePointService(
      getAccessToken: () => widget.authService.accessToken ?? '',
    );
    _loadItems();
  }

  Future<void> _loadItems() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Ensure we have a valid token
      await widget.authService.getValidAccessToken();

      final items = widget.folderId != null
          ? await _spService.listFolderItems(widget.folderId!,
              driveId: widget.driveId)
          : await _spService.listRootItems(driveId: widget.driveId);

      if (!mounted) return;
      setState(() {
        _items = items;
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

  void _openFolder(SharePointItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileBrowserScreen(
          authService: widget.authService,
          folderId: item.id,
          folderName: item.name,
          driveId: item.driveId ?? widget.driveId,
        ),
      ),
    );
  }

  Future<void> _openFile(SharePointItem item) async {
    setState(() => _isLoading = true);

    try {
      await widget.authService.getValidAccessToken();

      String? viewUrl = await _spService.getFilePreviewUrl(item.id,
          driveId: item.driveId ?? widget.driveId);
      viewUrl ??= item.webUrl ??
          await _spService.getFileWebUrl(item.id,
              driveId: item.driveId ?? widget.driveId);

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (viewUrl != null) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => FileViewerScreen(
              url: viewUrl!,
              fileName: item.name,
              authService: widget.authService,
            ),
          ),
        );
      } else {
        _showSnackBar('Unable to open file: no URL available');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('Error opening file: $e');
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  IconData _getFileIcon(SharePointItem item) {
    if (item.isFolder) return Icons.folder;

    final name = item.name.toLowerCase();
    if (name.endsWith('.pdf')) return Icons.picture_as_pdf;
    if (name.endsWith('.doc') || name.endsWith('.docx')) {
      return Icons.description;
    }
    if (name.endsWith('.xls') || name.endsWith('.xlsx')) {
      return Icons.table_chart;
    }
    if (name.endsWith('.ppt') || name.endsWith('.pptx')) {
      return Icons.slideshow;
    }
    if (name.endsWith('.png') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.gif')) {
      return Icons.image;
    }
    if (name.endsWith('.mp4') || name.endsWith('.mov')) return Icons.video_file;
    return Icons.insert_drive_file;
  }

  Color _getFileColor(SharePointItem item) {
    if (item.isFolder) return Colors.amber[700]!;
    final name = item.name.toLowerCase();
    if (name.endsWith('.pdf')) return Colors.red;
    if (name.endsWith('.doc') || name.endsWith('.docx')) return Colors.blue;
    if (name.endsWith('.xls') || name.endsWith('.xlsx')) return Colors.green;
    if (name.endsWith('.ppt') || name.endsWith('.pptx')) return Colors.orange;
    return Colors.grey;
  }

  String _formatSize(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.folderName ?? 'My Files';

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        backgroundColor: const Color(0xFF0078D4),
        foregroundColor: Colors.white,
        actions: const [],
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
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadItems,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_open, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('No files found', style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadItems,
      child: ListView.separated(
        itemCount: _items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = _items[index];
          return ListTile(
            leading: Icon(
              _getFileIcon(item),
              color: _getFileColor(item),
              size: 36,
            ),
            title: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              item.isFolder
                  ? 'Folder'
                  : _formatSize(item.size),
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            trailing:
                item.isFolder ? const Icon(Icons.chevron_right) : null,
            onTap: () {
              if (item.isFolder) {
                _openFolder(item);
              } else {
                _openFile(item);
              }
            },
          );
        },
      ),
    );
  }
}
