import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/youtube_link.dart';

void main() {
  test('YouTube links keep the video id', () {
    expect(youtubeId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('https://www.youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('not a video'), isNull);
    expect(youtubeId('https://m.youtube.com/watch?v=dQw4w9WgXcQ&feature=share'), 'dQw4w9WgXcQ');
  });

  test('the player page points at the official embed with a youtube origin', () {
    final html = youtubeEmbedHtml('dQw4w9WgXcQ');
    expect(html.contains('https://www.youtube.com/embed/dQw4w9WgXcQ'), isTrue);
    expect(html.contains('playsinline=1'), isTrue);
    expect(html.contains('origin=https%3A%2F%2Fwww.youtube.com'), isTrue);
    expect(youtubeEmbedBase, 'https://www.youtube.com');
    expect(youtubeAppUri('dQw4w9WgXcQ').toString(), 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
  });
}
