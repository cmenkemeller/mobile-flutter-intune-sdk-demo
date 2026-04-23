import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class SharePointItem {
  final String id;
  final String name;
  final bool isFolder;
  final int? size;
  final String? webUrl;
  final String? mimeType;
  final DateTime? lastModified;
  final String? driveId;

  SharePointItem({
    required this.id,
    required this.name,
    required this.isFolder,
    this.size,
    this.webUrl,
    this.mimeType,
    this.lastModified,
    this.driveId,
  });

  factory SharePointItem.fromJson(Map<String, dynamic> json,
      {String? driveId}) {
    return SharePointItem(
      id: json['id'] as String,
      name: json['name'] as String,
      isFolder: json['folder'] != null,
      size: json['size'] as int?,
      webUrl: json['webUrl'] as String?,
      mimeType: json['file']?['mimeType'] as String?,
      lastModified: json['lastModifiedDateTime'] != null
          ? DateTime.tryParse(json['lastModifiedDateTime'] as String)
          : null,
      driveId: driveId ?? json['parentReference']?['driveId'] as String?,
    );
  }
}

class SharePointSite {
  final String id;
  final String displayName;
  final String? description;
  final String? webUrl;

  SharePointSite({
    required this.id,
    required this.displayName,
    this.description,
    this.webUrl,
  });

  factory SharePointSite.fromJson(Map<String, dynamic> json) {
    return SharePointSite(
      id: json['id'] as String,
      displayName: (json['displayName'] as String?) ?? json['name'] as String? ?? 'Unnamed Site',
      description: json['description'] as String?,
      webUrl: json['webUrl'] as String?,
    );
  }
}

class SharePointDrive {
  final String id;
  final String name;
  final String? description;
  final String? webUrl;
  final String? driveType;

  SharePointDrive({
    required this.id,
    required this.name,
    this.description,
    this.webUrl,
    this.driveType,
  });

  factory SharePointDrive.fromJson(Map<String, dynamic> json) {
    return SharePointDrive(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'Documents',
      description: json['description'] as String?,
      webUrl: json['webUrl'] as String?,
      driveType: json['driveType'] as String?,
    );
  }
}

class SharePointPage {
  final String id;
  final String title;
  final String? webUrl;
  final String? description;
  final DateTime? lastModified;

  SharePointPage({
    required this.id,
    required this.title,
    this.webUrl,
    this.description,
    this.lastModified,
  });

  factory SharePointPage.fromJson(Map<String, dynamic> json) {
    return SharePointPage(
      id: json['id'] as String,
      title: (json['title'] as String?) ??
          json['name'] as String? ??
          'Untitled',
      webUrl: json['webUrl'] as String?,
      description: json['description'] as String?,
      lastModified: json['lastModifiedDateTime'] != null
          ? DateTime.tryParse(json['lastModifiedDateTime'] as String)
          : null,
    );
  }
}

class SharePointService {
  final String Function() _getAccessToken;

  SharePointService({required String Function() getAccessToken})
      : _getAccessToken = getAccessToken;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${_getAccessToken()}',
        'Accept': 'application/json',
      };

  /// List items in the root of the user's default drive or a specific drive.
  Future<List<SharePointItem>> listRootItems({String? driveId}) async {
    final path = driveId != null
        ? '${AppConfig.graphBaseUrl}/drives/$driveId/root/children'
        : '${AppConfig.graphBaseUrl}/me/drive/root/children';
    final url = Uri.parse(path);
    final response = await http.get(url, headers: _headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load files: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    final items = (data['value'] as List)
        .map((item) => SharePointItem.fromJson(
            item as Map<String, dynamic>,
            driveId: driveId))
        .toList();
    return items;
  }

  /// List items inside a specific folder by item ID.
  Future<List<SharePointItem>> listFolderItems(String itemId,
      {String? driveId}) async {
    final path = driveId != null
        ? '${AppConfig.graphBaseUrl}/drives/$driveId/items/$itemId/children'
        : '${AppConfig.graphBaseUrl}/me/drive/items/$itemId/children';
    final url = Uri.parse(path);
    final response = await http.get(url, headers: _headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load folder: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    final items = (data['value'] as List)
        .map((item) => SharePointItem.fromJson(
            item as Map<String, dynamic>,
            driveId: driveId))
        .toList();
    return items;
  }

  /// Get a preview/embed URL for a file.
  Future<String?> getFilePreviewUrl(String itemId, {String? driveId}) async {
    final path = driveId != null
        ? '${AppConfig.graphBaseUrl}/drives/$driveId/items/$itemId/preview'
        : '${AppConfig.graphBaseUrl}/me/drive/items/$itemId/preview';
    final url = Uri.parse(path);
    final response = await http.post(url, headers: _headers);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['getUrl'] as String?;
    }

    return null;
  }

  /// Get the web URL for a file (fallback for viewing).
  Future<String?> getFileWebUrl(String itemId, {String? driveId}) async {
    final path = driveId != null
        ? '${AppConfig.graphBaseUrl}/drives/$driveId/items/$itemId'
        : '${AppConfig.graphBaseUrl}/me/drive/items/$itemId';
    final url = Uri.parse(path);
    final response = await http.get(url, headers: _headers);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['webUrl'] as String?;
    }

    return null;
  }

  /// Search files across the user's drive.
  Future<List<SharePointItem>> searchFiles(String query,
      {String? driveId}) async {
    final base = driveId != null
        ? '${AppConfig.graphBaseUrl}/drives/$driveId'
        : '${AppConfig.graphBaseUrl}/me/drive';
    final url = Uri.parse(
        "$base/root/search(q='${Uri.encodeComponent(query)}')");
    final response = await http.get(url, headers: _headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Search failed: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    final items = (data['value'] as List)
        .map((item) => SharePointItem.fromJson(
            item as Map<String, dynamic>,
            driveId: driveId))
        .toList();
    return items;
  }

  /// List all SharePoint sites the user can access.
  /// Uses the root site hostname as a broad search term to discover all sites,
  /// since Graph API has no "list all" endpoint for delegated permissions.
  Future<List<SharePointSite>> listSites() async {
    // Get the root site to extract the SharePoint hostname
    final rootUrl = Uri.parse('${AppConfig.graphBaseUrl}/sites/root');
    final rootResponse = await http.get(rootUrl, headers: _headers);

    if (rootResponse.statusCode != 200) {
      throw Exception(
          'Failed to load root site: ${rootResponse.statusCode} ${rootResponse.body}');
    }

    final rootData = jsonDecode(rootResponse.body);
    final siteCollection = rootData['siteCollection'] as Map<String, dynamic>?;
    final hostname = siteCollection?['hostname'] as String? ??
        (rootData['webUrl'] as String? ?? '');

    // Extract the tenant prefix from hostname (e.g. "contoso" from "contoso.sharepoint.com")
    // and use it as a broad search to discover all sites
    String searchTerm = hostname;
    if (hostname.contains('.sharepoint.')) {
      searchTerm = hostname.split('.sharepoint.').first;
    }

    if (searchTerm.isEmpty) {
      return [];
    }

    // Search using the tenant name — this returns all sites matching the tenant
    final searchUrl = Uri.parse(
        '${AppConfig.graphBaseUrl}/sites?search=${Uri.encodeComponent(searchTerm)}');
    final searchResponse = await http.get(searchUrl, headers: _headers);

    if (searchResponse.statusCode != 200) {
      throw Exception(
          'Failed to search sites: ${searchResponse.statusCode} ${searchResponse.body}');
    }

    final data = jsonDecode(searchResponse.body);
    final sites = (data['value'] as List)
        .map((s) => SharePointSite.fromJson(s as Map<String, dynamic>))
        .toList();

    // Sort alphabetically by display name
    sites.sort((a, b) =>
        a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));

    return sites;
  }

  /// Search for SharePoint sites by keyword.
  Future<List<SharePointSite>> searchSites(String query) async {
    final url = Uri.parse(
        '${AppConfig.graphBaseUrl}/sites?search=${Uri.encodeComponent(query)}');
    final response = await http.get(url, headers: _headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load sites: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    final sites = (data['value'] as List)
        .map((s) => SharePointSite.fromJson(s as Map<String, dynamic>))
        .toList();
    return sites;
  }

  /// List document libraries (drives) for a SharePoint site.
  Future<List<SharePointDrive>> listSiteDrives(String siteId) async {
    final url =
        Uri.parse('${AppConfig.graphBaseUrl}/sites/$siteId/drives');
    final response = await http.get(url, headers: _headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load drives: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    final drives = (data['value'] as List)
        .map((d) => SharePointDrive.fromJson(d as Map<String, dynamic>))
        .toList();
    return drives;
  }

  /// List pages for a SharePoint site.
  Future<List<SharePointPage>> listSitePages(String siteId) async {
    final url =
        Uri.parse('${AppConfig.graphBaseUrl}/sites/$siteId/pages');
    final response = await http.get(url, headers: _headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load pages: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    final pages = (data['value'] as List)
        .map((p) => SharePointPage.fromJson(p as Map<String, dynamic>))
        .toList();
    return pages;
  }
}
