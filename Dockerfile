# Tools to build and run the Hakoniwa TurtleBot3 demo. It contains no source
# code: hakoniwa_ws is mounted at /hakoniwa_ws. See doc/02_environment.md.
FROM ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f AS uv

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

ENV DEBIAN_FRONTEND=noninteractive
# In this order: build tools, libraries to build with, OpenGL through Mesa, and
# what Godot loads at run time
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential ca-certificates cmake curl git ninja-build pkg-config python3-dev unzip \
        libboost-dev libegl-dev libgl-dev libglfw3-dev libopengl-dev nlohmann-json3-dev \
        libegl-mesa0 libgl1-mesa-dri libglx-mesa0 mesa-utils \
        libdbus-1-3 libfontconfig1 libxcursor1 libxi6 libxinerama1 libxkbcommon-x11-0 libxrandr2 \
    && rm -rf /var/lib/apt/lists/*

# Programs that are not in apt. MuJoCo must be the version in
# hakoniwa-mujoco-robots/MUJOCO_VERSION.txt.
ARG GODOT_VERSION=4.6.3-stable
ARG GODOT_SHA256=d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3
ARG MUJOCO_VERSION=4.2.0
ARG MUJOCO_SHA256=dcee29be206ff8a6505e976c92276943eefc5b7dc74a5ff3cd2522ef03df3152
RUN cd /tmp \
    && curl -fsSLo godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" \
    && curl -fsSLo mujoco.tar.gz "https://github.com/google-deepmind/mujoco/releases/download/${MUJOCO_VERSION}/mujoco-${MUJOCO_VERSION}-linux-x86_64.tar.gz" \
    && echo "${GODOT_SHA256}  godot.zip" | sha256sum -c - \
    && echo "${MUJOCO_SHA256}  mujoco.tar.gz" | sha256sum -c - \
    && unzip -q godot.zip \
    && install -m 755 "Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && install -d /opt/mujoco \
    && tar -xzf mujoco.tar.gz -C /opt/mujoco --strip-components=1 --no-same-owner \
    && rm -rf /tmp/*

COPY --from=uv /uv /usr/local/bin/uv
COPY requirements.txt /tmp/requirements.txt
RUN uv venv --python /usr/bin/python3 --system-site-packages /opt/hakoniwa-venv \
    && uv pip install --no-cache --python /opt/hakoniwa-venv --require-hashes -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

# Give the user of the base image the ids of the user on the host, so that files
# in the workspace have the same owner on both sides
ARG HOST_UID=1000
ARG HOST_GID=1000
RUN groupmod --non-unique --gid "${HOST_GID}" ubuntu \
    && usermod --non-unique --uid "${HOST_UID}" --gid "${HOST_GID}" ubuntu \
    && chown -R ubuntu:ubuntu /home/ubuntu \
    && install -d -o ubuntu -g ubuntu /hakoniwa_ws

COPY --chmod=755 hako-env hako-build /usr/local/bin/
RUN echo '. /usr/local/bin/hako-env' >> /etc/bash.bashrc

USER ubuntu
WORKDIR /hakoniwa_ws
ENTRYPOINT ["hako-env"]
CMD ["sleep", "infinity"]
