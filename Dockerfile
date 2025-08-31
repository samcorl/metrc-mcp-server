FROM ruby:3.2-alpine

RUN apk add --no-cache sqlite sqlite-dev build-base

WORKDIR /app

COPY Gemfile Gemfile.lock* ./
RUN bundle install --without development

COPY . .

EXPOSE 3333

CMD ["bin/mcp_http_server"]