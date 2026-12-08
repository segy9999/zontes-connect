import 'package:flutter_test/flutter_test.dart';
import 'package:zontes_connect/core/youtube_link.dart';

void main() {
  test('YouTube links keep the video id', () {
    expect(youtubeId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('https://www.youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('not a video'), isNull);
  });
}
