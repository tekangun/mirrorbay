-- MirrorBay Commands: opens the device command menu. install.sh fills in @SCRIPT@.
on run
	do shell script quoted form of "@SCRIPT@" & " --commands > /dev/null 2>&1 &"
end run
