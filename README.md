# KitsuQ

KitsuQ is a Flutter-based media discovery application that fetches data from the AniList API using GraphQL.
The project was originally built as a practical exercise to explore GraphQL integration in Flutter, handling complex data schemas, and implementing a modern dark-themed user interface.

The application allows users to search for anime and manga, view detailed media information, watch trailers, and browse recommendations.

## Features
- Search for anime and manga using the AniList GraphQL API
- Toggle between Romaji and English titles globally
- Detailed media information including scores, status, and genres
- Character lists and voice actor information
- Media recommendations based on the current entry
- Integrated video player for trailers
- Streaming links and external site redirections
- Manga details and basic reader interface
- Dark-themed UI with interactive elements like flip cards
- Splash screen with custom animations

## Tech Stack
- Flutter
- GraphQL (graphql_flutter)
- Networking: Dio and HTTP
- State Management: ValueNotifier and StatefulWidget
- Media Playback: video_player and chewie
- Image Handling: cached_network_image and photo_view
- Animations: flutter_flip_card and another_flutter_splash_screen

## Project Structure
```
KitsuQ-main
├── lib
│   ├── APIServices
│   │   └── GraphQLPain.dart       # GraphQL queries and client configuration
│   ├── AnimeInfoPage
│   │   └── KitsuQAnimeDetails.dart # Detailed views for anime entries
│   ├── Custom Widgets
│   │   └── KitsuQCustomWidgets.dart # Reusable UI components (Search bars, toggles, etc.)
│   ├── MangaPage
│   │   ├── manga_details_page.dart # Detailed views for manga entries
│   │   └── manga_reader_page.dart  # Basic manga reading interface
│   ├── PlayerPage
│   │   └── video_player_page.dart  # Trailer and video playback implementation
│   ├── SearchPage
│   │   └── Home.dart               # Main search interface and results handling
│   └── main.dart                   # Application entry point and splash screen
├── images                          # Assets including logos and splash animations
├── pubspec.yaml                    # Project dependencies and configuration
└── README.md
```

## Main Modules

### GraphQL Integration
The application uses `graphql_flutter` to communicate with the AniList API. 
The core logic resides in `APIServices/GraphQLPain.dart`, which defines:
- GraphQL client initialization with `HttpLink` and `InMemoryStore`.
- Dynamic query generation for search results based on media type (Anime/Manga).
- Specific queries for fetching detailed media information by ID.

### Media Discovery
The `SearchPage` module provides the main entry point for users to:
- Input search queries via a custom search bar.
- Toggle search filters between Anime and Manga.
- Switch title displays between Romaji and English using a global toggle.
- View paginated results fetched from the AniList API.

### Detailed Information
The `AnimeInfoPage` and `MangaPage` modules handle the display of rich media data, including:
- High-resolution banners and cover images.
- Detailed descriptions and metadata (episodes, chapters, status, etc.).
- Interactive character lists with images.
- Embedded trailer playback using the `chewie` and `video_player` packages.
- Dynamic recommendation lists that allow for continuous browsing.

## Setup and Installation

### Prerequisites
- Flutter SDK
- Android Studio / VS Code with Flutter extensions
- An active internet connection (for AniList API)

### Steps to Run
1. Clone the repository:
   ```bash
   git clone https://github.com/yourusername/KitsuQ.git
   ```
2. Navigate to the project directory:
   ```bash
   cd KitsuQ-main
   ```
3. Install dependencies:
   ```bash
   flutter pub get
   ```
4. Run the application:
   ```bash
   flutter run
   ```

## Purpose of the Project
This project was created as a practical application to learn and demonstrate:
- GraphQL integration in a mobile environment.
- Complex JSON parsing and data mapping in Dart.
- Custom UI development with Flutter widgets.
- Handling multimedia content (Video and Images).
- Managing app state using standard Flutter patterns.
- Implementing smooth transitions and animations.

## Project Status
This project is discontinued as its original learning objectives have been met. No further updates, maintenance, or feature additions will be provided. It is preserved here for reference and educational purposes.

## License
This project is licensed under the MIT License. See the LICENSE file for details.
