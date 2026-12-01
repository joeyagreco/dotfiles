#!/bin/bash

# usage: imageresize w={widthpx} h={heightpx} p={percentage}
# resizes the image in the clipboard and saves it as a png to the downloads folder.
# takes 1, 2, or 3 params in any order.
# w or h alone keeps the aspect ratio, and w with h sets the exact size.
# p scales the image, and runs after w and h when they are also given.

usage() {
	echo "Usage: imageresize w={widthpx} h={heightpx} p={percentage}"
	echo "Give at least one param, e.g. imageresize w=800"
}

fail() {
	echo "Error: $1" >&2
	exit 1
}

if [ $# -eq 0 ]; then
	usage >&2
	exit 1
fi

width=""
height=""
percentage=""

for param in "$@"; do
	value="${param#*=}"
	case "$param" in
	w=* | h=*)
		[[ "$value" =~ ^0*[1-9][0-9]{0,4}$ ]] || fail "'$param' must be a whole number of pixels from 1 to 99999"
		;;
	p=*)
		value="${value%\%}"
		[[ "$value" =~ ^([0-9]{1,5}(\.[0-9]+)?|\.[0-9]+)$ && "$value" =~ [1-9] ]] || fail "'$param' must be a percentage greater than 0"
		;;
	*)
		echo "Error: unknown param '$param'" >&2
		usage >&2
		exit 1
		;;
	esac

	case "$param" in
	w=*)
		[ -z "$width" ] || fail "w was given more than once"
		width="$value"
		;;
	h=*)
		[ -z "$height" ] || fail "h was given more than once"
		height="$value"
		;;
	p=*)
		[ -z "$percentage" ] || fail "p was given more than once"
		percentage="$value"
		;;
	esac
done

temp_dir=$(mktemp -d) || fail "could not create a temp directory"
trap 'rm -rf "$temp_dir"' EXIT
source_image="$temp_dir/source.png"

# a file copied in finder also puts its icon in the clipboard as an image, so the file must be checked first.
clipboard_file=$(osascript -e 'POSIX path of (the clipboard as «class furl»)' 2>/dev/null)

if [ -f "$clipboard_file" ]; then
	# appkit applies the exif rotation to the pixels, and sips does not.
	osascript -l JavaScript - "$clipboard_file" "$source_image" >/dev/null 2>&1 <<'JAVASCRIPT'
ObjC.import("AppKit");
function run(argv) {
	const image = $.NSImage.alloc.initWithContentsOfFile(argv[0]);
	const bitmap = $.NSBitmapImageRep.imageRepWithData(image.TIFFRepresentation);
	bitmap.representationUsingTypeProperties($.NSBitmapImageFileTypePNG, $()).writeToFileAtomically(argv[1], true);
}
JAVASCRIPT
	[ -s "$source_image" ] || fail "the file in the clipboard is not an image: $clipboard_file"
else
	osascript - "$source_image" >/dev/null 2>&1 <<'APPLESCRIPT'
on run argv
	set imageData to the clipboard as «class PNGf»
	set outputFile to open for access (POSIX file (item 1 of argv)) with write permission
	write imageData to outputFile
	close access outputFile
end run
APPLESCRIPT
	[ -s "$source_image" ] || fail "there is no image in the clipboard"
fi

source_width=$(sips -g pixelWidth "$source_image" | awk '/pixelWidth/ {print $2}')
source_height=$(sips -g pixelHeight "$source_image" | awk '/pixelHeight/ {print $2}')
[[ "$source_width" =~ ^[0-9]+$ && "$source_height" =~ ^[0-9]+$ ]] || fail "could not read the image size"

read -r new_width new_height <<<"$(awk -v source_width="$source_width" -v source_height="$source_height" -v width="$width" -v height="$height" -v percentage="$percentage" '
function to_pixels(size) {
	size = int(size + 0.5)
	return size < 1 ? 1 : size
}
BEGIN {
	new_width = width != "" ? width : (height != "" ? source_width * height / source_height : source_width)
	new_height = height != "" ? height : (width != "" ? source_height * width / source_width : source_height)
	scale = percentage != "" ? percentage / 100 : 1
	print to_pixels(new_width * scale), to_pixels(new_height * scale)
}')"

output_path="$DOWNLOADS_PATH/imageresize-${new_width}x${new_height}-$(date "+%Y%m%d%H%M%S").png"

sips -z "$new_height" "$new_width" "$source_image" --out "$output_path" >/dev/null 2>&1
[ -s "$output_path" ] || fail "could not resize the image to ${new_width}x${new_height}"

echo "resized ${source_width}x${source_height} -> ${new_width}x${new_height}"
echo "saved to $output_path"
