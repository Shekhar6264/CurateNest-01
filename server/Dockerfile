FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production \
    MONGOMS_DISABLE_POSTINSTALL=1 \
    MONGOMS_RUNTIME_DOWNLOAD=false
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && mkdir uploads && chown node:node uploads
COPY . .
USER node
EXPOSE 5000
CMD ["sh", "start-container.sh"]
