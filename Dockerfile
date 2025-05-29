# vim: ts=2 sw=2 noet

# This is a Next.JS Dockerfile, heavily influenced by the example from
# https://github.com/vercel/next.js/blob/1d5338f767b7e80a7a64e1e846da3cfc3abe1d13/examples/with-docker/Dockerfile

# This uses a multi-stage build, in order to take advantage of layer caching.
# Stage 1 holds the downloaded-and-installed Node.JS modules, and should only
#  change if the underlying OS, the package.json, or the package-lock.json
#  changes.
# Stage 2 holds our application's code.  It will change if Stage 1 or the code
#  changes.  So, if the code changes but the dependencies do not, we will be
#  able to skip rebuilding Stage 1.
# The final Stage is used to run the program.  It will change if Stages 1 or 2
#  change.
# Copying files from Stage to Stage ensures that the minimum required files are
#  copied, reducing container image size.

# Pull in our base image
FROM node:22-alpine AS base
LABEL org.opencontainers.image.base.name="node:22-alpine"

# Make sure the NPM in our base image is up-to-date
RUN npm install -g npm

# Set some image metadata!
# NOTE: Some of the OCI labels are set automatically by the GitHub Actions workflow.
#       For labes not set automatically, you'll need to set them both here
#       *and* in the workflow.
# NOTE: org.opencontainers.image.base.name is set above this block, as a subtle
#       reminder that, when you change the source image, you also need to
#       update the label!
LABEL org.opencontainers.image.documentation="TBD"
#LABEL org.opencontainers.image.description gets set to the repo's description
#LABEL org.opencontainers.image.licenses gets set to the license GitHub detects
#LABEL org.opencontainers.image.source gets set to the repo's URL
#LABEL org.opencontainers.image.title gets set to the repo's name
#LABEL org.opencontainers.image.url gets set to the repo's URL
#LABEL org.opencontainers.image.version gets set to the repo's branch/tag name


# STAGE 1: Install & Build Packages
FROM base AS stage1

# All work will be done inside /app
WORKDIR /app

# Install the libc6-compat package.
# Why?  See https://github.com/nodejs/docker-node/tree/b4117f9333da4138b03a546ec926ef50a31506c3#nodealpine
RUN apk add --no-cache libc6-compat

# Copy in our list of depdencies, then install from that list.
COPY package.json package-lock.json ./
RUN npm ci


# STAGE 2: Build our code
FROM base AS stage2

# In /app, copy node_modules from Stage 1
WORKDIR /app
COPY --from=stage1 /app/node_modules ./node_modules

# Copy our code into the container
COPY . .

# Build our application, using the modules from Stage 1.
# NOTE: In the app's `next.config`, it needs to ensure the output goes into the
#  "standalone" directory.
RUN npm run build


# STAGE 3: Copy Stage 2 build output
FROM base AS stage3

# Make a Node.JS user
RUN addgroup --system --gid 1001 nodejs && \
    adduser --system --uid 1001 nextjs

# Again, we're working inside /app
WORKDIR /app

# Copy files from the repo's /app into the image's /app
COPY --from=stage2 /app .

# Copy the output of `npm run build`
COPY --from=stage2 --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=stage2 --chown=nextjs:nodejs /app/.next/static ./.next/static

# Now that we have the files, how do we run the server?
USER nextjs

EXPOSE 3838
ENV HOSTNAME=0.0.0.0
ENV PORT=3838

CMD ["node", "server.js"]
