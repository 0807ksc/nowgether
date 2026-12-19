CREATE TABLE topics (
	code VARCHAR(24) NOT NULL, 
	label VARCHAR(64) NOT NULL, 
	PRIMARY KEY (code), 
	UNIQUE (label)
);

CREATE TABLE users (
	id SERIAL NOT NULL, 
	handle VARCHAR(40) NOT NULL, 
	name VARCHAR(40) NOT NULL, 
	token_hash VARCHAR(64) NOT NULL, 
	PRIMARY KEY (id), 
	UNIQUE (handle), 
	UNIQUE (token_hash)
);

CREATE TABLE blocks (
	user_id INTEGER NOT NULL, 
	target INTEGER NOT NULL, 
	PRIMARY KEY (user_id, target), 
	CHECK (user_id <> target), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(target) REFERENCES users (id)
);

CREATE INDEX blocks_reverse ON blocks (target);

CREATE TABLE follows (
	user_id INTEGER NOT NULL, 
	target INTEGER NOT NULL, 
	favorite BOOLEAN NOT NULL, 
	PRIMARY KEY (user_id, target), 
	CHECK (user_id <> target), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(target) REFERENCES users (id)
);

CREATE INDEX follows_delivery ON follows (target, favorite);

CREATE TABLE photos (
	id SERIAL NOT NULL, 
	owner INTEGER NOT NULL, 
	capture_id VARCHAR(80) NOT NULL, 
	fingerprint VARCHAR(64) NOT NULL, 
	day VARCHAR(10) NOT NULL, 
	received INTEGER NOT NULL, 
	eligible INTEGER NOT NULL, 
	timing VARCHAR(12) DEFAULT '30m' NOT NULL, 
	revision INTEGER NOT NULL, 
	caption VARCHAR(80) NOT NULL, 
	tags VARCHAR(80) NOT NULL, 
	status VARCHAR(16) NOT NULL, 
	published INTEGER, 
	topic VARCHAR(24), 
	PRIMARY KEY (id), 
	CHECK (timing IN ('immediate','10m','30m','1h','manual','paused')), 
	CHECK (status <> 'public' OR timing NOT IN ('manual','paused')), 
	UNIQUE (owner, capture_id), 
	CHECK (eligible >= received), 
	CHECK (status IN ('pending','approved','held','blocked','public','deleted')), 
	CHECK (status <> 'public' OR (published IS NOT NULL AND published >= eligible)), 
	FOREIGN KEY(owner) REFERENCES users (id), 
	FOREIGN KEY(topic) REFERENCES topics (code)
);

CREATE INDEX photo_author ON photos (owner, status, published DESC);

CREATE INDEX photo_due ON photos (status, eligible);

CREATE INDEX photo_feed ON photos (status, published DESC, id DESC);

CREATE INDEX photo_pod ON photos (day, topic, status, owner);

CREATE TABLE publication_preferences (
	user_id INTEGER NOT NULL, 
	timing VARCHAR(12) NOT NULL, 
	PRIMARY KEY (user_id), 
	CHECK (timing IN ('immediate','10m','30m','1h','manual')), 
	FOREIGN KEY(user_id) REFERENCES users (id)
);

CREATE TABLE assets (
	photo_id INTEGER NOT NULL, 
	jpeg BYTEA NOT NULL, 
	PRIMARY KEY (photo_id), 
	FOREIGN KEY(photo_id) REFERENCES photos (id)
);

CREATE TABLE comments (
	id SERIAL NOT NULL, 
	user_id INTEGER NOT NULL, 
	photo_id INTEGER NOT NULL, 
	body VARCHAR(200) NOT NULL, 
	created INTEGER NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(photo_id) REFERENCES photos (id)
);

CREATE INDEX comment_thread ON comments (photo_id, id);

CREATE TABLE likes (
	user_id INTEGER NOT NULL, 
	photo_id INTEGER NOT NULL, 
	PRIMARY KEY (user_id, photo_id), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(photo_id) REFERENCES photos (id)
);

CREATE TABLE notifications (
	id SERIAL NOT NULL, 
	user_id INTEGER NOT NULL, 
	photo_id INTEGER NOT NULL, 
	seen BOOLEAN NOT NULL, 
	created INTEGER NOT NULL, 
	PRIMARY KEY (id), 
	UNIQUE (user_id, photo_id), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(photo_id) REFERENCES photos (id)
);

CREATE INDEX inbox ON notifications (user_id, created DESC);

CREATE TABLE reports (
	user_id INTEGER NOT NULL, 
	photo_id INTEGER NOT NULL, 
	reason VARCHAR(80) NOT NULL, 
	PRIMARY KEY (user_id, photo_id), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(photo_id) REFERENCES photos (id)
);

CREATE TABLE reviews (
	id SERIAL NOT NULL, 
	photo_id INTEGER NOT NULL, 
	revision INTEGER NOT NULL, 
	decision VARCHAR(16) NOT NULL, 
	topic VARCHAR(24), 
	confidence FLOAT NOT NULL, 
	reviewed INTEGER NOT NULL, 
	PRIMARY KEY (id), 
	CHECK (confidence BETWEEN 0 AND 1), 
	FOREIGN KEY(photo_id) REFERENCES photos (id), 
	FOREIGN KEY(topic) REFERENCES topics (code)
);

CREATE TABLE saved (
	user_id INTEGER NOT NULL, 
	photo_id INTEGER NOT NULL, 
	PRIMARY KEY (user_id, photo_id), 
	FOREIGN KEY(user_id) REFERENCES users (id), 
	FOREIGN KEY(photo_id) REFERENCES photos (id)
);

