import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'main.dart';

const avatarCount = 19;

String _asset(String id) => 'assets/images/avatar_$id.jpg';

/// True when the saved path is a built-in avatar and not an uploaded photo.
bool isAvatar(String? path) => path != null && path.startsWith('avatar:');

/// The rider's picture: the chosen avatar, or the uploaded photo at [url].
ImageProvider? riderImage(String? path, String? url) {
  if (isAvatar(path)) return AssetImage(_asset(path!.substring(7)));
  return url == null ? null : NetworkImage(url);
}

/// A round picture, or the rider's initial until one is chosen.
class RiderPicture extends StatelessWidget {
  const RiderPicture({super.key, required this.name, required this.image, required this.radius});

  final String name;
  final ImageProvider? image;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: lavender,
        backgroundImage: image,
        child: image != null
            ? null
            : Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(
                    color: purple, fontSize: radius * 0.9, fontWeight: FontWeight.w800)),
      );
}

/// Shows the avatar grid. Returns the value to save, or null if closed.
Future<String?> chooseAvatar(BuildContext context, String? current) =>
    showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * 0.6,
          child: Column(children: [
            const Text('Choose an avatar',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Expanded(
              child: GridView.count(
                crossAxisCount: 4,
                padding: const EdgeInsets.all(16),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: [
                  for (var i = 1; i <= avatarCount; i++)
                    GestureDetector(
                      onTap: () =>
                          Navigator.pop(sheet, 'avatar:${i.toString().padLeft(2, '0')}'),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: current == 'avatar:${i.toString().padLeft(2, '0')}'
                              ? purple
                              : Colors.transparent,
                        ),
                        child: ClipOval(
                            child: Image.asset(_asset(i.toString().padLeft(2, '0')),
                                fit: BoxFit.cover)),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
