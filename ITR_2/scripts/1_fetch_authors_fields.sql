USE DATABASE IDS;
USE SCHEMA PUBLIC;

CREATE OR REPLACE TABLE IDS.PUBLIC.IDS_WITH_TOP_CONCEPT AS
SELECT
    i.ID                                      AS AUTHOR_ID,
    oa.OPENALEX_CONCEPT_DETAILS               AS RAW_CONCEPTS,

    -- top concept (by score, then array order)
    c.value:id::string                        AS TOP_CONCEPT_ID,
    c.value:display_name::string              AS TOP_CONCEPT_NAME,
    c.value:level::int                        AS TOP_CONCEPT_LEVEL,
    c.value:score::float                      AS TOP_CONCEPT_SCORE,
    c.value:wikidata::string                  AS TOP_CONCEPT_WIKIDATA

FROM IDS.PUBLIC.IDS i
LEFT JOIN SNOWFLAKE_PUBLIC_DATA_FREE.PUBLIC_DATA_FREE.OPENALEX_AUTHORS_INDEX oa
       ON i.ID = oa.OPENALEX_AUTHOR_ID
, LATERAL FLATTEN(
      input => oa.OPENALEX_CONCEPT_DETAILS,
      outer => TRUE
  ) c
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY i.ID
    ORDER BY (c.value:score)::float DESC, c.index
) = 1;
IDS.PUBLIC

