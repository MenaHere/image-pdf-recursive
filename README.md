# Image to PDF (Recursive Folder)

A Flutter desktop app for Linux and Windows that converts images to PDFs recursively through a directory tree.

## Features

- **Recursive scanning** — finds all leaf folders containing images
- **Preview & select** — accordion folder view with thumbnails, checkboxes to include/exclude images
- **Drag-to-sort** — reorder images within each folder before conversion
- **Image grouping** — right-click multi-select to group images into a single combined page (horizontal or vertical)
- **Sort options** — sort folders by name or time, ascending or descending
- **Small PDFs** — JPEG passthrough (no re-encoding), other formats re-encoded as JPEG quality 85
- **Low memory** — lazy thumbnail loading, sequential processing, configurable concurrency

## Supported Formats

PNG, JPG, GIF, BMP, TIFF, TGA, ICO, WebP, PSD, EXR, PNM

## Building

### Linux

```bash
cd app
flutter build linux --release
# Output: build/linux/x64/release/bundle/image_pdf_rf
```

### Windows

```bash
cd app
flutter build windows --release
# Output: build/windows/x64/runner/Release/
```

## Requirements

- Flutter 3.41.9+ (Dart 3.11.5+)
- Linux: `libgtk-3-dev`, `liblzma-dev`, `clang`, `cmake`, `ninja-build`
- Windows: Visual Studio 2022 with "Desktop development with C++" workload

## Usage

1. Click **Select Folder** to choose a directory
2. Choose sort order (optional)
3. Click **Preview & Convert** to review images
4. Expand folders, check/uncheck images, drag to reorder, right-click to group
5. Click **Convert to PDFs** — outputs go to `<selected_folder>/pdfs/`

## Changelog

See [CHANGELOG](CHANGELOG) for version history.
