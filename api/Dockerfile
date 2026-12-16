FROM ruby:3.4-bookworm
WORKDIR /app
COPY Gemfile Gemfile.lock ./
RUN bundle install
COPY . .
EXPOSE 3000
CMD ["ruby", "bin/rails", "server", "-b", "0.0.0.0"]
