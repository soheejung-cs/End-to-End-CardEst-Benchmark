-- STATS-CEB schema for CUBRID (from datasets/stats_simplified/stats.sql)
-- SERIAL -> INT, TIMESTAMP -> DATETIME; the reserved words Date and Count are quoted with [ ]
CREATE TABLE users (Id INT, Reputation INT, CreationDate DATETIME, Views INT, UpVotes INT, DownVotes INT);
CREATE TABLE posts (Id INT, PostTypeId SMALLINT, CreationDate DATETIME, Score INT, ViewCount INT, OwnerUserId INT, AnswerCount INT, CommentCount INT, FavoriteCount INT, LastEditorUserId INT);
CREATE TABLE postLinks (Id INT, CreationDate DATETIME, PostId INT, RelatedPostId INT, LinkTypeId SMALLINT);
CREATE TABLE postHistory (Id INT, PostHistoryTypeId SMALLINT, PostId INT, CreationDate DATETIME, UserId INT);
CREATE TABLE comments (Id INT, PostId INT, Score SMALLINT, CreationDate DATETIME, UserId INT);
CREATE TABLE votes (Id INT, PostId INT, VoteTypeId SMALLINT, CreationDate DATETIME, UserId INT, BountyAmount SMALLINT);
CREATE TABLE badges (Id INT, UserId INT, [Date] DATETIME);
CREATE TABLE tags (Id INT, [Count] INT, ExcerptPostId INT);
