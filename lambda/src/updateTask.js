import { UpdateCommand } from "@aws-sdk/lib-dynamodb";
import { docClient } from "./db.js";

export const updateTask = async (id, data) => {
  const updateExpression = [];
  const expressionAttributeValues = {};

  Object.entries(data).forEach(([key, value]) => {
    updateExpression.push(`${key} = :${key}`);
    expressionAttributeValues[`:${key}`] = value;
  });

  const result = await docClient.send(
    new UpdateCommand({
      TableName: process.env.TABLE_NAME,
      Key: { id },
      UpdateExpression: `SET ${updateExpression.join(", ")}`,
      ExpressionAttributeValues: expressionAttributeValues,
      ReturnValues: "ALL_NEW"
    })
  );

  return result.Attributes;
};
