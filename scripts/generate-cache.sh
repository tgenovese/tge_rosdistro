#!/bin/bash -e

script_path="$(realpath "${BASH_SOURCE[0]}")"
script_dir="$(dirname "${script_path}")"

# Move into rosdistro_cache directory
cache_dir="${script_dir}/../rosdistro_cache"
pushd "${cache_dir}/"

# Download upstream cache to make rebuilding way faster
#for dist in jazzy lyrical rolling; do
#    echo "Downloading upstream ${dist}-cache.yaml.gz"
#    curl -fsSL "http://repo.ros2.org/rosdistro_cache/${dist}-cache.yaml.gz" -o "${dist}-cache.yaml.gz"
#done

# Rebuild cache files, adding our packages
rosdistro_build_cache "${script_dir}/../index-v4.yaml"

# Remove a dependency from one package's entry in a cache (.yaml.gz and .yaml).
# The cache holds each package's package.xml on a single line, so this only
# touches the "  <package>: <?xml ..." line. Fails if the dependency is still there.
remove_dependency() {
    local dist="$1" pkg="$2" dep="$3"
    local gz="${dist}-cache.yaml.gz"
    local tmp

    [ -f "${gz}" ] || return 0
    tmp="$(mktemp)"
    gzip -dc "${gz}" | sed "/^  ${pkg}: /s|${dep}||" > "${tmp}"
    if gzip -dc "${gz}" | cmp -s - "${tmp}"; then
        echo "- ${dist}: ${pkg} doesn't have ${dep}, nothing to remove"
    else
        echo "- ${dist}: removing ${dep} from ${pkg}"
        cp "${tmp}" "${dist}-cache.yaml"
        gzip -9 -n -c "${tmp}" > "${gz}"
    fi
    rm -f "${tmp}"

    if gzip -dc "${gz}" | grep "^  ${pkg}: " | grep -qF "${dep}"; then
        echo "ERROR: ${dist}: ${dep} is still in ${pkg}" >&2
        exit 1
    fi
}

# ament_cmake_ros 0.15.8 (lyrical) has
#   <exec_depend>rmw_test_fixture_implementation</exec_depend>
# which creates a cycle:
#   ament_cmake_ros -> rmw_test_fixture_implementation -> rmw_implementation
#     -> rmw_desert -> ament_cmake_ros (buildtool_depend of every ROS package)
# and colcon-ros-buildfarm can't order the build. rosdistro_build_cache copies it
# from the upstream package.xml every time the package's release changes, so
# remove it here. Only from ament_cmake_ros: launch_testing_ros has the same
# exec_depend but isn't part of a cycle.
remove_dependency lyrical ament_cmake_ros '<exec_depend>rmw_test_fixture_implementation</exec_depend>'

popd
