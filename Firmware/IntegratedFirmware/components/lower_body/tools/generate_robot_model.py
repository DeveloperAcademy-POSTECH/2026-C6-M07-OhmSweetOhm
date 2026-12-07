#!/usr/bin/env python3
"""Regenerate the lower_body C++ model from Yangpaca's URDF and foot pads."""

import argparse
import math
from pathlib import Path
import struct
from xml.etree import ElementTree as ET


TO_FIRMWARE = ((0, -1, 0), (1, 0, 0), (0, 0, 1))
IDENTITY = ((1, 0, 0), (0, 1, 0), (0, 0, 1))
SIDES = ("l", "r")
LEG_JOINTS = ("hip_roll", "hip_pitch", "knee_pitch", "ankle_pitch")
ARM_JOINTS = ("shoulder_pitch", "arm_roll")


def vector(text):
    values = tuple(map(float, text.split()))
    if len(values) != 3 or not all(map(math.isfinite, values)):
        raise ValueError(f"Invalid vector: {text}")
    return values


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def rotate(matrix, point):
    return tuple(dot(row, point) for row in matrix)


def multiply(a, b):
    columns = tuple(zip(*b))
    return tuple(tuple(dot(row, column) for column in columns) for row in a)


def origin(element):
    pose = element.find("origin")
    if pose is None:
        return (0, 0, 0), IDENTITY
    roll, pitch, yaw = vector(pose.get("rpy", "0 0 0"))
    cr, cp, cy = map(math.cos, (roll, pitch, yaw))
    sr, sp, sy = map(math.sin, (roll, pitch, yaw))
    return vector(pose.get("xyz", "0 0 0")), (
        (cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr),
        (sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr),
        (-sp, cp * sr, cp * cr),
    )


def compose(parent, local):
    p, r = parent
    offset, orientation = local
    return tuple(x + y for x, y in zip(p, rotate(r, offset))), multiply(r, orientation)


def chain(joints, names, parent):
    for name in names:
        joint = joints[name]
        if joint.get("type") != "revolute" or joint.find("parent").get("link") != parent:
            raise ValueError(f"Unexpected joint or parent for {name}")
        yield joint
        parent = child(joint)


def child(joint):
    return joint.find("child").get("link")


def axis(joint):
    raw = vector(joint.find("axis").get("xyz"))
    length = math.hypot(*raw)
    if length == 0:
        raise ValueError(f"Zero axis for {joint.get('name')}")
    return tuple(value / length for value in raw)


def leg_geometry(leg):
    pose = ((0, 0, 0), TO_FIRMWARE)
    frames = []
    for joint, expected in zip(leg, ((1, 0, 0),) + ((0, 1, 0),) * 3):
        pose = compose(pose, origin(joint))
        actual = rotate(pose[1], axis(joint))
        if math.dist(actual, expected) > 1e-4:
            raise ValueError(f"{joint.get('name')} violates the analytic IK axis convention")
        frames.append(pose)
    roll_origin, pitch_origin = (frame[0] for frame in frames[:2])
    hip = (pitch_origin[0], roll_origin[1], roll_origin[2])
    if abs(pitch_origin[2] - roll_origin[2]) > 1e-6:
        raise ValueError("Hip roll and pitch axes must intersect for the analytic IK")
    return hip, frames[-1]


def sole_frame(foot, foot_pose, mesh_dir, mesh_file):
    collision, = (
        collision for collision in foot.findall("collision")
        if collision.find("geometry/mesh") is not None
        and Path(collision.find("geometry/mesh").get("filename")).name == mesh_file
    )
    mesh = mesh_dir / collision.find("geometry/mesh").get("filename")
    data = mesh.read_bytes()
    if len(data) < 84 or len(data) != 84 + 50 * struct.unpack_from("<I", data, 80)[0]:
        raise ValueError(f"Expected a binary STL: {mesh}")
    pad_origin, pad_rotation = compose(foot_pose, origin(collision))
    points = [
        tuple(a + b for a, b in zip(pad_origin, rotate(pad_rotation, triangle[start:start + 3])))
        for triangle in struct.iter_unpack("<12fH", data[84:])
        for start in (3, 6, 9)
    ]
    # At URDF zero, the pads are flat. Use the bounds center of the bottom
    # surface, allowing 0.01 mm for the rounded URDF rotations.
    z = min(point[2] for point in points)
    contact = [point for point in points if point[2] <= z + 1e-5]
    x_values, y_values, _ = zip(*contact)
    width = max(y_values) - min(y_values)
    length = max(x_values) - min(x_values)
    if width < 1e-3 or length < 1e-3:
        raise ValueError(f"Missing flat contact surface in {mesh}")
    x = min(x_values) + length / 2
    y = min(y_values) + width / 2
    p, r = foot_pose
    inverse = tuple(zip(*r))
    return rotate(inverse, tuple(a - b for a, b in zip((x, y, z), p))), inverse


def inertial(link, frame):
    element = link.find("inertial")
    point, _ = compose(frame, origin(element))
    mass = float(element.find("mass").get("value"))
    return mass, point


def f(value):
    if abs(value) < 5e-12:
        value = 0.0
    result = f"{value:.9g}"
    return result + ("f" if "." in result or "e" in result else ".0f")


def vec(values):
    return "{" + ", ".join(map(f, values)) + "}"


def mm(values):
    return vec(value * 1000 for value in values)


def joint_spec(pose, direction, indent):
    p, r = pose
    padding = " " * indent
    rows = "\n".join(f"{padding}        {vec(row)}," for row in r)
    return f"{{\n{padding}    {mm(p)},\n{padding}    {{\n{rows}\n{padding}    }},\n{padding}    {vec(direction)},\n{padding}}}"


def inertia_spec(mass_point):
    mass, point = mass_point
    return "{" + f"{f(mass)}, {mm(point)}" + "}"


def emit(urdf):
    root = ET.parse(urdf).getroot()
    joints = {j.get("name"): j for j in root.findall("joint")}
    links = {link.get("name"): link for link in root.findall("link")}
    torso = "torso_assembly"
    legs = [list(chain(joints, (f"{s}_{name}" for name in LEG_JOINTS), torso)) for s in SIDES]
    arms = [list(chain(joints, (f"{s}_{name}" for name in ARM_JOINTS), torso)) for s in SIDES]
    head, = chain(joints, ("head_pitch",), torso)
    geometry = [leg_geometry(leg) for leg in legs]
    base_center = tuple((a + b) / 2 for a, b in zip(geometry[0][0], geometry[1][0]))
    base = tuple(-v for v in base_center), TO_FIRMWARE
    local = ((0, 0, 0), IDENTITY)

    def joint_table(groups, labels):
        rows = []
        for side, group in zip(("Left", "Right"), groups):
            rows.append(f"    {{  // {side}")
            for i, (joint, label) in enumerate(zip(group, labels)):
                pose = compose(base, origin(joint)) if i == 0 else origin(joint)
                rows.append(f"        // {label}")
                rows.append("        " + joint_spec(pose, axis(joint), 8) + ",")
            rows.append("    },")
        return "\n".join(rows)

    leg_links = [[inertial(links[child(j)], local) for j in leg] for leg in legs]
    arm_links = [[inertial(links[child(j)], local) for j in arm] for arm in arms]
    torso_link = inertial(links[torso], base)
    head_parts = [inertial(links[child(head)], local)]
    for side in SIDES:
        ear, = chain(joints, (f"{side}_ear",), child(head))
        head_parts.append(inertial(links[child(ear)], origin(ear)))
    # The firmware's UpperBodyPose has no ear angles. Fold the ears into
    # the head at URDF zero so their masses follow head pitch.
    head_mass = sum(mass for mass, _ in head_parts)
    head_com = tuple(sum(mass * point[i] for mass, point in head_parts) / head_mass for i in range(3))
    total = torso_link[0] + head_mass + sum(mass for row in leg_links + arm_links for mass, _ in row)

    sole_rows = "\n".join(
        "    " + joint_spec(sole_frame(links[child(leg[-1])], g[1], urdf.parent, f"foot_pad_{s}.stl"), (0, 0, 0), 4) + ","
        for s, leg, g in zip(SIDES, legs, geometry)
    )
    hip_rows = "\n".join("    " + mm(a - b for a, b in zip(hip, base_center)) + "," for hip, _ in geometry)

    def link_rows(groups):
        return "\n".join("    {" + ", ".join(map(inertia_spec, group)) + "}," for group in groups)

    return f"""#pragma once

// Generated by tools/generate_robot_model.py from yangpaca.urdf and the foot-pad STLs.
// Frame B: +x forward, +y left, +z up, centered between the hip-axis intersections.
// Positions are in mm. Angles are in rad. Side order is left, right.

namespace tilt::model {{

struct JointSpec {{
    float origin_mm[3];
    float rotation[3][3];
    float axis[3];
}};

struct LinkInertial {{
    float mass_kg;
    float com_mm[3];
}};

inline constexpr JointSpec LEG_JOINT[2][4] = {{
{joint_table(legs, LEG_JOINTS)}
}};

// Fixed transform from each foot link to the center of its pad contact surface.
inline constexpr JointSpec SOLE_FIXED[2] = {{
{sole_rows}
}};

inline constexpr float HIP_POINT_MM[2][3] = {{
{hip_rows}
}};

inline constexpr LinkInertial LEG_LINK[2][4] = {{
{link_rows(leg_links)}
}};
inline constexpr LinkInertial TORSO = {inertia_spec(torso_link)};
inline constexpr JointSpec HEAD_PITCH = {joint_spec(compose(base, origin(head)), axis(head), 0)};
inline constexpr LinkInertial HEAD = {inertia_spec((head_mass, head_com))};
inline constexpr JointSpec ARM_JOINT[2][2] = {{
{joint_table(arms, ARM_JOINTS)}
}};
inline constexpr LinkInertial ARM_LINK[2][2] = {{
{link_rows(arm_links)}
}};
inline constexpr float TOTAL_MASS_KG = {f(total)};

}}  // namespace tilt::model
"""


def main():
    lower_body = Path(__file__).resolve().parents[1]
    urdf = lower_body.parents[2] / "Simulation/Yangpaca/yangpaca.urdf"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if the checked-in header is stale")
    args = parser.parse_args()
    result = emit(urdf)
    header = lower_body / "include/kinematics/RobotModel.h"
    if args.check:
        if result != header.read_text(encoding="utf-8"):
            parser.exit(1, f"{header} is stale. Run {Path(__file__).name} to regenerate it.\n")
    else:
        header.write_text(result, encoding="utf-8")


if __name__ == "__main__":
    main()
