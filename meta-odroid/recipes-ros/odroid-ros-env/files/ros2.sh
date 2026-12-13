# ROS 2 environment for login shells (/etc/profile.d/ros2.sh), like
# "source /opt/ros/jazzy/setup.bash" on Ubuntu.

if [ -f /opt/ros/jazzy/setup.sh ]; then
    . /opt/ros/jazzy/setup.sh
elif [ -f /opt/ros/jazzy/local_setup.sh ]; then
    . /opt/ros/jazzy/local_setup.sh
fi

# The root filesystem is read-only, so ROS can't use ~/.ros:
#   ROS_HOME     persistent settings (e.g. ros2 daemon state) on /data
#   ROS_LOG_DIR  logs in RAM (/var/log is a tmpfs): they don't fill up /data,
#                and are gone after a reboot
export ROS_HOME=/data/ros
export ROS_LOG_DIR=/var/log/ros
mkdir -p "$ROS_HOME" "$ROS_LOG_DIR" 2>/dev/null
