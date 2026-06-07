ARG TARGET=archivematica-mcp-server
ARG UBUNTU_VERSION=24.04
ARG USER_ID=1000
ARG GROUP_ID=1000
ARG PYTHON_VERSION=3.10
ARG NODE_VERSION=24
ARG PYENV_DIR=/pyenv

# =============================================================================
# Stage 1: Base builder with development tools
# =============================================================================

FROM ubuntu:${UBUNTU_VERSION} AS base-builder

ARG PYENV_DIR=/pyenv

ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
	--mount=type=cache,target=/var/lib/apt,sharing=locked \
	set -ex \
	&& apt-get update \
	&& apt-get install -y --no-install-recommends \
		ca-certificates \
		curl \
		git \
		gnupg \
		libldap2-dev \
		libmysqlclient-dev \
		libsasl2-dev \
		libsqlite3-dev \
		locales \
		make \
		pkg-config \
		tzdata

RUN locale-gen en_US.UTF-8

ENV PYENV_ROOT=${PYENV_DIR}/data
ENV PATH=$PYENV_ROOT/shims:$PYENV_ROOT/bin:$PATH

# =============================================================================
# Stage 2: Python builder using pyenv
# =============================================================================

FROM base-builder AS pyenv-builder

ARG PYTHON_VERSION

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
	--mount=type=cache,target=/var/lib/apt,sharing=locked \
	set -ex \
	&& apt-get update \
	&& apt-get install -y --no-install-recommends \
		build-essential \
		libbz2-dev \
		libffi-dev \
		liblzma-dev \
		libncursesw5-dev \
		libreadline-dev \
		libsqlite3-dev \
		libssl-dev \
		libxml2-dev \
		libxmlsec1-dev \
		tk-dev \
		xz-utils \
		zlib1g-dev

RUN set -ex \
	&& curl --retry 3 -L https://github.com/pyenv/pyenv-installer/raw/master/bin/pyenv-installer | bash \
	&& pyenv install ${PYTHON_VERSION} \
	&& pyenv global ${PYTHON_VERSION}

COPY requirements.txt /tmp/requirements.txt

RUN --mount=type=cache,target=/root/.cache/pip,sharing=locked \
	set -ex \
	&& pyenv exec python3 -m pip install --upgrade pip setuptools \
	&& pyenv exec python3 -m pip install --requirement /tmp/requirements.txt \
	&& pyenv rehash

# =============================================================================
# Stage 3: Dashboard frontend builder
# =============================================================================

FROM node:${NODE_VERSION} AS archivematica-dashboard-frontend-builder

ARG USER_ID
ARG GROUP_ID

WORKDIR /src/src/archivematica/dashboard/frontend

COPY src/archivematica/dashboard/frontend/package.json /src/src/archivematica/dashboard/frontend/package.json
COPY src/archivematica/dashboard/frontend/package-lock.json /src/src/archivematica/dashboard/frontend/package-lock.json

RUN --mount=type=cache,target=/root/.npm,sharing=locked \
	set -ex \
	&& npm clean-install

COPY src/archivematica/dashboard/frontend /src/src/archivematica/dashboard/frontend
COPY src/archivematica/dashboard/media/images /src/src/archivematica/dashboard/media/images

RUN npm run build \
	&& chown -R ${USER_ID}:${GROUP_ID} /src/src/archivematica/dashboard/frontend/node_modules

# =============================================================================
# Stage 4: Base runtime with Archivematica repos and tools
# =============================================================================

FROM base-builder AS base

ARG USER_ID
ARG GROUP_ID
ARG PYENV_DIR=/pyenv

RUN set -ex \
	&& UBUNTU_CODENAME=$(grep -Po '(?<=^VERSION_CODENAME=).+' /etc/os-release) \
	&& UBUNTU_ARCH=$(dpkg --print-architecture) \
	&& curl --retry 3 -fsSL https://packages.archivematica.org/1.18.x/key.asc | gpg --dearmor -o /etc/apt/keyrings/archivematica-1.18.x.gpg \
	&& echo "deb [arch=${UBUNTU_ARCH} signed-by=/etc/apt/keyrings/archivematica-1.18.x.gpg] http://packages.archivematica.org/1.18.x/ubuntu-externals ${UBUNTU_CODENAME} main" > /etc/apt/sources.list.d/archivematica-external.list

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
	--mount=type=cache,target=/var/lib/apt,sharing=locked \
	set -ex \
	&& apt-get update \
	&& apt-get install -y --no-install-recommends \
		atool \
		bulk-extractor \
		clamav \
		coreutils \
		ffmpeg \
		g++ \
		gcc \
		gearman \
		gettext \
		ghostscript \
		hashdeep \
		imagemagick \
		inkscape \
		libimage-exiftool-perl \
		libldap2-dev \
		libmysqlclient-dev \
		libsasl2-dev \
		libssl-dev \
		libxml2-dev \
		libxslt1-dev \
		logapp \
		md5deep \
		mediaconch \
		mediainfo \
		nfs-common \
		openjdk-8-jre-headless \
		p7zip-full \
		pbzip2 \
		pst-utils \
		python3-lxml \
		rsync \
		sleuthkit \
		tesseract-ocr \
		tree \
		unar \
		unrar-free \
		uuid

# User management - handle UID/GID conflicts
RUN set -ex \
	&& { \
		grp=$(getent group "${GROUP_ID}" | cut -d: -f1 || true); \
		if [ -n "${grp}" ]; then groupdel --force "${grp}"; fi; \
		usr=$(getent passwd "${USER_ID}" | cut -d: -f1 || true); \
		if [ -n "${usr}" ]; then userdel --remove "${usr}"; fi; \
	} \
	&& groupadd --gid ${GROUP_ID} --system archivematica \
	&& useradd --uid ${USER_ID} --gid ${GROUP_ID} --home-dir /var/archivematica --system archivematica \
	&& mkdir -p /var/archivematica/sharedDirectory \
	&& chown -R archivematica:archivematica /var/archivematica

# Download and update ClamAV signatures
RUN freshclam --quiet || true

USER archivematica

COPY --chown=${USER_ID}:${GROUP_ID} --from=pyenv-builder --link ${PYENV_DIR} ${PYENV_DIR}
COPY --chown=${USER_ID}:${GROUP_ID} . /src

ENV PYTHONPATH=/src/src

# =============================================================================
# Stage 5: MCP Client
# =============================================================================

FROM base AS archivematica-mcp-client

ENV DJANGO_SETTINGS_MODULE=archivematica.MCPClient.settings.common

ENTRYPOINT ["pyenv", "exec", "python3", "-m", "archivematica.MCPClient.archivematicaClient"]

# =============================================================================
# Stage 6: MCP Server
# =============================================================================

FROM base AS archivematica-mcp-server

ENV DJANGO_SETTINGS_MODULE=archivematica.MCPServer.settings.common

ENTRYPOINT ["pyenv", "exec", "python3", "-m", "archivematica.MCPServer.archivematicaMCP"]

# =============================================================================
# Stage 7: Dashboard
# =============================================================================

FROM base AS archivematica-dashboard

ARG USER_ID
ARG GROUP_ID

USER root

RUN set -ex \
	&& mkdir -p \
		/src/src/archivematica/dashboard/static \
		/src/src/archivematica/dashboard/media \
	&& chown -R archivematica:archivematica /src/src/archivematica/dashboard

USER archivematica

COPY --chown=${USER_ID}:${GROUP_ID} --from=archivematica-dashboard-frontend-builder /src/src/archivematica/dashboard/frontend/dist /src/src/archivematica/dashboard/frontend/dist

ENV DJANGO_SETTINGS_MODULE=archivematica.dashboard.settings.local
ENV AM_GUNICORN_BIND=0.0.0.0:8000
ENV FORWARDED_ALLOW_IPS=*

RUN set -ex \
	&& pyenv exec python3 -m archivematica.dashboard.manage collectstatic --noinput --clear \
	&& pyenv exec python3 -m archivematica.dashboard.manage compilemessages

ENV DJANGO_SETTINGS_MODULE=archivematica.dashboard.settings.production

EXPOSE 8000

ENTRYPOINT ["pyenv", "exec", "python3", "-m", "gunicorn", "--config=/src/src/archivematica/dashboard/install/dashboard.gunicorn-config.py", "archivematica.dashboard.wsgi:application"]

# =============================================================================
# Default target
# =============================================================================

FROM ${TARGET}
