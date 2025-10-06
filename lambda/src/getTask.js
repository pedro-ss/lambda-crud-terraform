import { GetCommand } from "@aws-sdk/lib-dynamodb";
import { docClient } from "./db.js";

export const getTask = async (id) => {
  const result = await docClient.send(
    new GetCommand({
      TableName: process.env.TABLE_NAME,
      Key: { id }
    })
  );

  return result.task;
};
