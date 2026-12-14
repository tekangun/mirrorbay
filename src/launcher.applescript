-- MirrorBay launcher: runs the bundled shell script in the background.
on run
	set s to POSIX path of (path to resource "mirrorbay.sh")
	do shell script quoted form of s & " > /dev/null 2>&1 &"
end run
