BEGIN

  LET k_min INTEGER := 1;
  LET k_max INTEGER := 1;

  LET k INTEGER := k_min;

  WHILE (k <= k_max) DO


    EXECUTE IMMEDIATE
    'CREATE OR REPLACE TEMP TABLE works_refs_shard AS
     SELECT
       w.OPENALEX_WORK_ID                      AS citing_work_id,
       w.OPENALEX_AUTHOR_IDS                   AS citing_authors,
       r.value::string                         AS cited_work_id
     FROM SNOWFLAKE_PUBLIC_DATA_FREE.PUBLIC_DATA_FREE.OPENALEX_WORKS_INDEX w,
          LATERAL FLATTEN(input => w.REFERENCED_OPENALEX_WORK_IDS) r
     WHERE w.REFERENCED_OPENALEX_WORK_IDS IS NOT NULL
       AND MOD(ABS(HASH(w.OPENALEX_WORK_ID)), 100) = ' || k || ';';

    EXECUTE IMMEDIATE
    'CREATE OR REPLACE TEMP TABLE firstauthor_edges_shard AS
     SELECT
       (wr.citing_authors[0])::string      AS citing_author_id,
       (w2.OPENALEX_AUTHOR_IDS[0])::string AS cited_author_id
     FROM works_refs_shard wr
     JOIN SNOWFLAKE_PUBLIC_DATA_FREE.PUBLIC_DATA_FREE.OPENALEX_WORKS_INDEX w2
       ON wr.cited_work_id = w2.OPENALEX_WORK_ID
     WHERE wr.citing_authors IS NOT NULL
       AND w2.OPENALEX_AUTHOR_IDS IS NOT NULL
       AND ARRAY_SIZE(wr.citing_authors) > 0
       AND ARRAY_SIZE(w2.OPENALEX_AUTHOR_IDS) > 0
       AND wr.citing_authors[0] IS NOT NULL
       AND w2.OPENALEX_AUTHOR_IDS[0] IS NOT NULL
       AND (wr.citing_authors[0])::string <> (w2.OPENALEX_AUTHOR_IDS[0])::string;';

    EXECUTE IMMEDIATE
    'CREATE OR REPLACE TEMP TABLE firstauthor_edges_agg_shard AS
     SELECT
       citing_author_id,
       cited_author_id,
       COUNT(*) AS weight_full
     FROM firstauthor_edges_shard
     GROUP BY 1,2;';

    EXECUTE IMMEDIATE
    'CREATE OR REPLACE TABLE OPENALEX_FIRSTAUTHOR_EDGES_SHARD_K' || k || ' AS
     SELECT
       e.citing_author_id,
       a1.AUTHOR_NAME AS citing_author_name,
       e.cited_author_id,
       a2.AUTHOR_NAME AS cited_author_name,
       e.weight_full
     FROM firstauthor_edges_agg_shard e
     LEFT JOIN SNOWFLAKE_PUBLIC_DATA_FREE.PUBLIC_DATA_FREE.OPENALEX_AUTHORS_INDEX a1
       ON a1.OPENALEX_AUTHOR_ID = e.citing_author_id
     LEFT JOIN SNOWFLAKE_PUBLIC_DATA_FREE.PUBLIC_DATA_FREE.OPENALEX_AUTHORS_INDEX a2
       ON a2.OPENALEX_AUTHOR_ID = e.cited_author_id;';

    -- 5) Optional: quick count to the worksheet output
    EXECUTE IMMEDIATE
    'SELECT ' || k || ' AS shard_k, COUNT(*) AS n_edges
       FROM OPENALEX_FIRSTAUTHOR_EDGES_SHARD_K' || k || ';';

    -- next shard
    LET k := k + 1;
  END WHILE;
END;